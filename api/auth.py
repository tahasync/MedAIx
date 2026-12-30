"""Verify Firebase and Neon Managed Better Auth access tokens."""

import logging
import os
import time
from urllib.parse import urlsplit

import jwt
from fastapi import Depends, HTTPException
from fastapi.security import HTTPAuthorizationCredentials, HTTPBearer
from jwt import PyJWKClient, PyJWKClientConnectionError
from sqlalchemy.exc import IntegrityError
from sqlalchemy.orm import Session

import database  # noqa: F401 - load dotenv before reading auth configuration
from database import get_db
from models import User

logger = logging.getLogger(__name__)
_FIREBASE_PROJECT_ID = os.getenv("FIREBASE_PROJECT_ID", "").strip()
if not _FIREBASE_PROJECT_ID:
    raise RuntimeError("FIREBASE_PROJECT_ID must be configured for Firebase Auth.")
_NEON_AUTH_BASE_URL = os.getenv("NEON_AUTH_BASE_URL", "").strip().rstrip("/")
_NEON_AUTH_JWKS_URL = os.getenv("NEON_AUTH_JWKS_URL", "").strip()
_neon_url = urlsplit(_NEON_AUTH_BASE_URL)
_NEON_AUTH_ISSUER = (
    f"{_neon_url.scheme}://{_neon_url.netloc}"
    if _neon_url.scheme and _neon_url.netloc
    else ""
)
_bearer = HTTPBearer(auto_error=False)
_recent_auth_bearer = HTTPBearer(auto_error=False)
_jwks_clients: dict[str, PyJWKClient] = {}


def firebase_project_id() -> str:
    return _FIREBASE_PROJECT_ID


def is_neon_claims(claims: dict[str, object]) -> bool:
    return bool(_NEON_AUTH_ISSUER) and claims.get("iss") == _NEON_AUTH_ISSUER


def _jwks(url: str) -> PyJWKClient:
    if url not in _jwks_clients:
        _jwks_clients[url] = PyJWKClient(url, cache_jwk_set=True, lifespan=3600, timeout=10)
    return _jwks_clients[url]


def _verify_with(token: str, *, url: str, issuer: str, algorithms: list[str], audience: str | None) -> dict[str, object]:
    key = _jwks(url).get_signing_key_from_jwt(token).key
    options: dict[str, object] = {"require": ["exp", "iat", "sub"]}
    if audience is None:
        options["verify_aud"] = False
    else:
        options["require"].append("aud")  # type: ignore[union-attr]
    return jwt.decode(token, key, algorithms=algorithms, audience=audience,
                      issuer=issuer, options=options)


def verify_access_token(token: str) -> dict[str, object]:
    """Verify either a Firebase ID token or a Neon Auth JWT."""
    outage = False
    providers: list[tuple[str, str, list[str], str | None]] = [
        ("https://www.googleapis.com/service_accounts/v1/jwk/securetoken@system.gserviceaccount.com",
         f"https://securetoken.google.com/{_FIREBASE_PROJECT_ID}", ["RS256"], _FIREBASE_PROJECT_ID),
    ]
    if _NEON_AUTH_JWKS_URL and _NEON_AUTH_BASE_URL:
        providers.append(
            (
                _NEON_AUTH_JWKS_URL,
                _NEON_AUTH_ISSUER,
                ["EdDSA", "ES256", "RS256"],
                _NEON_AUTH_ISSUER,
            )
        )
    for url, issuer, algorithms, audience in providers:
        try:
            claims = _verify_with(token, url=url, issuer=issuer,
                                  algorithms=algorithms, audience=audience)
            subject = claims.get("sub")
            if not isinstance(subject, str) or not subject or len(subject) > 128:
                raise jwt.InvalidTokenError("invalid subject")
            now = time.time()
            issued = claims.get("iat")
            if isinstance(issued, bool) or not isinstance(issued, (int, float)) or issued > now + 60:
                raise jwt.InvalidTokenError("invalid issued-at")
            if claims.get("iss") == f"https://securetoken.google.com/{_FIREBASE_PROJECT_ID}":
                auth_time = claims.get("auth_time")
                if isinstance(auth_time, bool) or not isinstance(auth_time, (int, float)) or auth_time > now + 60:
                    raise jwt.InvalidTokenError("invalid auth-time")
            return claims
        except PyJWKClientConnectionError:
            outage = True
        except jwt.PyJWTError:
            pass
        except Exception as exc:  # noqa: BLE001 - key service may fail independently
            logger.error("Could not verify auth token: %s", exc.__class__.__name__)
            outage = True
    if outage:
        raise HTTPException(status_code=503, detail="Sign-in is temporarily unavailable. Try again shortly.")
    raise HTTPException(status_code=401, detail="Your session has expired. Please sign in again.")


def require_recent_authentication(credentials: HTTPAuthorizationCredentials | None = Depends(_recent_auth_bearer)) -> dict[str, object]:
    if credentials is None or credentials.scheme.lower() != "bearer":
        raise HTTPException(status_code=401, detail="Please sign in again to continue.")
    claims = verify_access_token(credentials.credentials)
    stamp = claims.get("auth_time", claims.get("iat"))
    if isinstance(stamp, bool) or not isinstance(stamp, (int, float)) or time.time() - stamp > 300:
        raise HTTPException(status_code=401, detail="Please sign in again before deleting your account.", headers={"WWW-Authenticate": "Bearer"})
    return claims


def get_current_user(credentials: HTTPAuthorizationCredentials | None = Depends(_bearer), db: Session = Depends(get_db)) -> User:
    if credentials is None or credentials.scheme.lower() != "bearer":
        raise HTTPException(status_code=401, detail="Please sign in to continue.")
    claims = verify_access_token(credentials.credentials)
    subject = claims["sub"]
    if not isinstance(subject, str):
        raise HTTPException(status_code=401, detail="Your session has expired. Please sign in again.")
    issuer = claims.get("iss")
    is_firebase = issuer == f"https://securetoken.google.com/{_FIREBASE_PROJECT_ID}"
    if is_firebase and claims.get("email") and claims.get("email_verified") is not True:
        raise HTTPException(status_code=403, detail="Verify your email address before continuing.")
    raw_email = claims.get("email")
    email = raw_email.strip().lower() if isinstance(raw_email, str) and raw_email.strip() else None

    user = db.query(User).filter(User.auth_uid == subject).one_or_none()
    if user is None:
        provider_column = User.firebase_uid if is_firebase else User.neon_uid
        user = db.query(User).filter(provider_column == subject).one_or_none()
    verified_email = is_firebase or claims.get("email_verified") is True
    if user is None and email and verified_email:
        matches = db.query(User).filter(User.email == email).limit(2).all()
        if len(matches) == 1:
            user = matches[0]
    if user is None:
        # Legacy supabase_uid is non-null in existing installations and is kept
        # populated for compatibility while auth_uid is the canonical key.
        user = User(auth_uid=subject, firebase_uid=subject if is_firebase else None,
                    neon_uid=None if is_firebase else subject,
                    supabase_uid=subject, email=email)
        db.add(user)
        try:
            db.commit()
        except IntegrityError:
            db.rollback()
            user = db.query(User).filter(User.auth_uid == subject).one()
        return user

    changed = False
    if user.auth_uid is None:
        user.auth_uid = subject
        changed = True
    if is_firebase and user.firebase_uid != subject:
        user.firebase_uid = subject
        changed = True
    if not is_firebase and user.neon_uid != subject:
        user.neon_uid = subject
        changed = True
    if email is not None and user.email != email:
        user.email = email
        changed = True
    if changed:
        db.commit()
    return user
