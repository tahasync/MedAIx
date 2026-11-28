"""Firebase session checks for the MedAIx API.

The Flutter app signs in with Firebase Auth and sends its ID token as
``Authorization: Bearer``. This module verifies the token against Google's
public signing keys and maps the verified Firebase UID to a local user row.

No service-account private key is needed for token verification. Firebase
signs ID tokens asymmetrically, so verification uses Google's public keys.
"""

import logging
import os
import time

import jwt
from fastapi import Depends, HTTPException
from fastapi.security import HTTPAuthorizationCredentials, HTTPBearer
from jwt import PyJWKClient, PyJWKClientConnectionError
from sqlalchemy.exc import IntegrityError
from sqlalchemy.orm import Session

import database  # noqa: F401  # loads .env before FIREBASE_PROJECT_ID is read
from database import get_db
from models import User

logger = logging.getLogger(__name__)

# Firebase project ID is public app configuration, not a secret, but it must
# be explicit so a misconfigured service cannot accept another project's JWTs.
_FIREBASE_PROJECT_ID = os.getenv("FIREBASE_PROJECT_ID", "").strip()
if not _FIREBASE_PROJECT_ID:
    raise RuntimeError("FIREBASE_PROJECT_ID must be configured for Firebase Auth.")

_bearer = HTTPBearer(auto_error=False)
_recent_auth_bearer = HTTPBearer(auto_error=False)
_jwks_client: PyJWKClient | None = None
_jwks_for_project: str | None = None


def firebase_project_id() -> str:
    return _FIREBASE_PROJECT_ID


def _jwks() -> PyJWKClient:
    global _jwks_client, _jwks_for_project
    project_id = firebase_project_id()
    if _jwks_client is None or _jwks_for_project != project_id:
        # Google's signing keys rotate infrequently and publish cache headers.
        url = "https://www.googleapis.com/service_accounts/v1/jwk/securetoken@system.gserviceaccount.com"
        _jwks_client = PyJWKClient(url, cache_jwk_set=True, lifespan=3600, timeout=10)
        _jwks_for_project = project_id
    return _jwks_client


def verify_access_token(token: str) -> dict[str, object]:
    """Return the verified claims, or raise HTTPException."""
    try:
        signing_key = _jwks().get_signing_key_from_jwt(token)
        project_id = firebase_project_id()
        claims = jwt.decode(
            token,
            signing_key.key,
            algorithms=["RS256"],
            audience=project_id,
            issuer=f"https://securetoken.google.com/{project_id}",
            options={"require": ["exp", "iat", "auth_time", "sub"]},
        )
    except PyJWKClientConnectionError as exc:
        logger.error("Could not fetch Firebase signing keys: %s", exc.__class__.__name__)
        raise HTTPException(
            status_code=503,
            detail="Sign-in is temporarily unavailable. Try again shortly.",
        ) from exc
    except jwt.PyJWTError as exc:
        logger.info("Rejected session token: %s", exc.__class__.__name__)
        raise HTTPException(
            status_code=401,
            detail="Your session has expired. Please sign in again.",
        ) from exc
    except Exception as exc:  # noqa: BLE001 - JWKS outage, not a bad password
        logger.error("Could not verify session: %s", exc.__class__.__name__)
        raise HTTPException(
            status_code=503,
            detail="Sign-in is temporarily unavailable. Try again shortly.",
        ) from exc

    subject = claims.get("sub")
    auth_time = claims.get("auth_time")
    if (
        not isinstance(subject, str)
        or not subject
        or len(subject) > 128
        or isinstance(auth_time, bool)
        or not isinstance(auth_time, (int, float))
        or auth_time > time.time() + 60
    ):
        raise HTTPException(
            status_code=401,
            detail="Your session has expired. Please sign in again.",
        )
    return claims


def require_recent_authentication(
    credentials: HTTPAuthorizationCredentials | None = Depends(_recent_auth_bearer),
) -> dict[str, object]:
    """Require a verified Firebase sign-in within the last five minutes."""
    if credentials is None or credentials.scheme.lower() != "bearer":
        raise HTTPException(status_code=401, detail="Please sign in again to continue.")

    claims = verify_access_token(credentials.credentials)
    auth_time = claims.get("auth_time")
    if (
        isinstance(auth_time, bool)
        or not isinstance(auth_time, (int, float))
        or time.time() - auth_time > 300
    ):
        raise HTTPException(
            status_code=401,
            detail="Please sign in again before deleting your account.",
            headers={"WWW-Authenticate": "Bearer"},
        )
    return claims


def get_current_user(
    credentials: HTTPAuthorizationCredentials | None = Depends(_bearer),
    db: Session = Depends(get_db),
) -> User:
    """Verify the bearer token and return the matching local user.

    Creates the row on first sign-in. The client never chooses the user id;
    it always comes from the verified ``sub`` claim.

    The user stays attached to ``db``, the request-scoped session shared with
    the route handler, so profile updates can write to it directly.
    """
    if credentials is None or credentials.scheme.lower() != "bearer":
        raise HTTPException(
            status_code=401,
            detail="Please sign in to continue.",
        )

    claims = verify_access_token(credentials.credentials)
    subject = claims["sub"]
    if not isinstance(subject, str):
        raise HTTPException(
            status_code=401,
            detail="Your session has expired. Please sign in again.",
        )
    if claims.get("email") and claims.get("email_verified") is not True:
        raise HTTPException(
            status_code=403,
            detail="Verify your email address before continuing.",
        )

    # Firebase puts the verified sign-in address in the token. It is account data,
    # not a health answer, so it lives on the user row next to the name and
    # is never editable through PUT /profile.
    email = claims.get("email")
    email = email.strip().lower() if isinstance(email, str) and email.strip() else None

    user = db.query(User).filter(User.auth_uid == subject).one_or_none()
    if user is None:
        user = db.query(User).filter(User.firebase_uid == subject).one_or_none()
    if user is None:
        # Preserve accounts created by the app's earlier Firebase build or
        # by Supabase: Firebase IDs may have lived in the legacy supabase_uid
        # column, and a verified email can safely reconnect an existing row.
        user = db.query(User).filter(User.supabase_uid == subject).one_or_none()
        if user is None and email is not None:
            email_matches = db.query(User).filter(User.email == email).limit(2).all()
            if len(email_matches) == 1:
                user = email_matches[0]
        if user is not None:
            user.auth_uid = subject
            user.firebase_uid = subject
            if email is not None:
                user.email = email
            db.commit()
        else:
            # Keep old columns populated for the transition; authorization is
            # always by the Firebase UID in the neutral column.
            user = User(
                auth_uid=subject,
                firebase_uid=subject,
                supabase_uid=subject,
                email=email,
            )
            db.add(user)
            try:
                db.commit()
            except IntegrityError:
                # Two first requests raced; the other one won.
                db.rollback()
                user = db.query(User).filter(User.auth_uid == subject).one()
    else:
        changed = False
        if user.auth_uid != subject:
            user.auth_uid = subject
            changed = True
        if email is not None and user.email != email:
            user.email = email
            changed = True
        if changed:
            db.commit()
    return user
