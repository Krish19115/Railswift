import hashlib

from cryptography.fernet import Fernet, InvalidToken
from django.conf import settings


class WebPushConfigurationError(Exception):
    pass


def _fernet():
    key = settings.WEB_PUSH_ENCRYPTION_KEY.strip()
    if not key:
        raise WebPushConfigurationError("Web push subscription encryption is not configured.")
    try:
        return Fernet(key.encode("ascii"))
    except (ValueError, UnicodeEncodeError) as exc:
        raise WebPushConfigurationError("WEB_PUSH_ENCRYPTION_KEY must be a valid Fernet key.") from exc


def encrypt_subscription_value(value):
    return _fernet().encrypt(value.encode("utf-8")).decode("ascii")


def decrypt_subscription_value(value):
    try:
        return _fernet().decrypt(value.encode("ascii")).decode("utf-8")
    except (InvalidToken, ValueError, UnicodeError) as exc:
        raise WebPushConfigurationError("Stored push subscription cannot be decrypted with the current key.") from exc


def fingerprint_endpoint(endpoint):
    return hashlib.sha256(endpoint.encode("utf-8")).hexdigest()
