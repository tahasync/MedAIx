"""Firebase ID-token verification tests; all signing keys stay local."""

import time
from types import SimpleNamespace

import jwt
import pytest
from cryptography.hazmat.primitives.asymmetric import ec, rsa
from cryptography.hazmat.primitives.asymmetric import ed25519
from fastapi import HTTPException
from fastapi.security import HTTPAuthorizationCredentials
from jwt import PyJWKClientConnectionError, PyJWKClientError

import auth


@pytest.fixture(scope="module")
def signing_keys():
    private = rsa.generate_private_key(public_exponent=65537, key_size=2048)
    return private, private.public_key()


class _LocalJwks:
    def __init__(self, public_key):
        self.public_key = public_key

    def get_signing_key_from_jwt(self, token):
        header = jwt.get_unverified_header(token)
        if header.get("kid") != "local-test-key":
            raise PyJWKClientError("unknown key id")
        return SimpleNamespace(key=self.public_key)


def _claims(**overrides):
    now = int(time.time())
    return {
        "sub": "firebase-user-1",
        "aud": "tahasyncmedaix",
        "iss": "https://securetoken.google.com/tahasyncmedaix",
        "iat": now,
        "auth_time": now,
        "exp": now + 300,
        **overrides,
    }


def _token(private_key, claims=None, *, algorithm="RS256", kid="local-test-key"):
    return jwt.encode(
        claims or _claims(),
        private_key if algorithm == "RS256" else private_key,
        algorithm=algorithm,
        headers={"kid": kid},
    )


def _install_local_jwks(monkeypatch, public_key):
    monkeypatch.setattr(auth, "_jwks", lambda _url: _LocalJwks(public_key))


def _assert_unauthorized(call):
    with pytest.raises(HTTPException) as error:
        call()
    assert error.value.status_code == 401


def test_valid_firebase_token_is_accepted(monkeypatch, signing_keys):
    private, public = signing_keys
    _install_local_jwks(monkeypatch, public)

    claims = auth.verify_access_token(_token(private))

    assert claims["sub"] == "firebase-user-1"


def test_valid_neon_managed_auth_token_is_accepted(monkeypatch):
    private = ed25519.Ed25519PrivateKey.generate()
    monkeypatch.setattr(auth, "_NEON_AUTH_BASE_URL", "https://test.auth/neondb/auth")
    monkeypatch.setattr(auth, "_NEON_AUTH_ISSUER", "https://test.auth")
    monkeypatch.setattr(auth, "_NEON_AUTH_JWKS_URL", "https://test.auth/neondb/auth/jwks")
    monkeypatch.setattr(auth, "_jwks", lambda _url: _LocalJwks(private.public_key()))
    now = int(time.time())
    token = jwt.encode(
        {"sub": "neon-user-1", "iss": "https://test.auth",
         "aud": "https://test.auth", "iat": now, "exp": now + 300, "email": "person@example.com",
         "email_verified": True},
        private, algorithm="EdDSA", headers={"kid": "local-test-key"},
    )

    claims = auth.verify_access_token(token)

    assert claims["sub"] == "neon-user-1"
    assert claims["email_verified"] is True


def test_neon_identity_detection_uses_neon_issuer(monkeypatch):
    monkeypatch.setattr(auth, "_NEON_AUTH_ISSUER", "https://test.auth")
    assert auth.is_neon_claims({"iss": "https://test.auth"}) is True
    assert auth.is_neon_claims({"iss": "https://securetoken.google.com/tahasyncmedaix"}) is False


@pytest.mark.parametrize(
    "algorithm,private_key",
    [
        ("RS256", rsa.generate_private_key(public_exponent=65537, key_size=2048)),
        ("ES256", ec.generate_private_key(ec.SECP256R1())),
    ],
)
def test_neon_advertised_rsa_and_ecdsa_algorithms_are_accepted(
    monkeypatch, algorithm, private_key
):
    monkeypatch.setattr(auth, "_NEON_AUTH_BASE_URL", "https://test.auth/neondb/auth")
    monkeypatch.setattr(auth, "_NEON_AUTH_ISSUER", "https://test.auth")
    monkeypatch.setattr(auth, "_NEON_AUTH_JWKS_URL", "https://test.auth/neondb/auth/jwks")
    monkeypatch.setattr(auth, "_jwks", lambda _url: _LocalJwks(private_key.public_key()))
    now = int(time.time())
    token = jwt.encode(
        {"sub": "neon-user-1", "iss": "https://test.auth", "aud": "https://test.auth",
         "iat": now, "exp": now + 300},
        private_key, algorithm=algorithm, headers={"kid": "local-test-key"},
    )

    assert auth.verify_access_token(token)["sub"] == "neon-user-1"


def test_neon_token_without_auth_time_uses_iat_for_recent_auth(monkeypatch):
    now = time.time()
    monkeypatch.setattr(auth, "verify_access_token", lambda _token: {"sub": "n1", "iat": now - 299})
    credentials = HTTPAuthorizationCredentials(scheme="Bearer", credentials="verified-by-test-double")
    assert auth.require_recent_authentication(credentials)["sub"] == "n1"


@pytest.mark.parametrize(
    "claims",
    [
        _claims(exp=int(time.time()) - 60),
        _claims(aud="another-project"),
        _claims(iss="https://securetoken.google.com/another-project"),
        _claims(sub=""),
        _claims(sub="u" * 129),
        _claims(auth_time=int(time.time()) + 3600),
        {key: value for key, value in _claims().items() if key != "sub"},
    ],
)
def test_invalid_claims_are_rejected(monkeypatch, signing_keys, claims):
    private, public = signing_keys
    _install_local_jwks(monkeypatch, public)

    _assert_unauthorized(lambda: auth.verify_access_token(_token(private, claims)))


def test_none_algorithm_is_rejected(monkeypatch, signing_keys):
    private, public = signing_keys
    _install_local_jwks(monkeypatch, public)
    token = jwt.encode(_claims(), key=None, algorithm="none", headers={"kid": "local-test-key"})

    _assert_unauthorized(lambda: auth.verify_access_token(token))


def test_hs256_algorithm_confusion_is_rejected(monkeypatch, signing_keys):
    private, public = signing_keys
    _install_local_jwks(monkeypatch, public)
    public_numbers = public.public_numbers()
    modulus = public_numbers.n.to_bytes((public_numbers.n.bit_length() + 7) // 8, "big")
    token = jwt.encode(
        _claims(),
        key=modulus,
        algorithm="HS256",
        headers={"kid": "local-test-key"},
    )

    _assert_unauthorized(lambda: auth.verify_access_token(token))


def test_unknown_key_id_is_rejected(monkeypatch, signing_keys):
    private, public = signing_keys
    _install_local_jwks(monkeypatch, public)

    _assert_unauthorized(
        lambda: auth.verify_access_token(
            _token(private, kid="not-a-known-key")
        )
    )


def test_google_key_fetch_outage_returns_service_unavailable(monkeypatch):
    class OfflineJwks:
        def get_signing_key_from_jwt(self, _token):
            raise PyJWKClientConnectionError("offline")

    monkeypatch.setattr(auth, "_NEON_AUTH_BASE_URL", "")
    monkeypatch.setattr(auth, "_NEON_AUTH_JWKS_URL", "")
    monkeypatch.setattr(auth, "_jwks", lambda _url: OfflineJwks())
    with pytest.raises(HTTPException) as error:
        auth.verify_access_token("unverified-token")
    assert error.value.status_code == 503


@pytest.mark.parametrize("age_seconds", [301, 3600])
def test_recent_auth_rejects_old_sign_in(monkeypatch, age_seconds):
    monkeypatch.setattr(
        auth,
        "verify_access_token",
        lambda _token: {"auth_time": time.time() - age_seconds},
    )
    credentials = HTTPAuthorizationCredentials(
        scheme="Bearer",
        credentials="verified-by-test-double",
    )

    with pytest.raises(HTTPException) as error:
        auth.require_recent_authentication(credentials)

    assert error.value.status_code == 401
    assert "sign in again" in error.value.detail.lower()


def test_recent_auth_accepts_sign_in_within_five_minutes(monkeypatch):
    monkeypatch.setattr(
        auth,
        "verify_access_token",
        lambda _token: {"sub": "firebase-user-1", "auth_time": time.time() - 299},
    )
    credentials = HTTPAuthorizationCredentials(
        scheme="Bearer",
        credentials="verified-by-test-double",
    )

    claims = auth.require_recent_authentication(credentials)

    assert claims["sub"] == "firebase-user-1"
