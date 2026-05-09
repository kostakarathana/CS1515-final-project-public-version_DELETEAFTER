from base64 import b64decode
from datetime import datetime, timezone

from pydantic import BaseModel, ConfigDict, Field, field_validator


class EncryptedMessage(BaseModel):
    """Opaque message envelope accepted by the relay."""

    id: str = Field(..., min_length=1)
    from_id: str = Field(..., min_length=1, alias="from")
    to: str = Field(..., min_length=1)
    nonce: str = Field(..., min_length=1)
    ciphertext: str = Field(..., min_length=1)
    timestamp: str = Field(
        default_factory=lambda: datetime.now(timezone.utc).isoformat().replace("+00:00", "Z"),
        min_length=1,
    )

    model_config = ConfigDict(populate_by_name=True, extra="forbid")

    @field_validator("nonce")
    @classmethod
    def nonce_must_be_base64_12_bytes(cls, value: str) -> str:
        decoded = _decode_base64(value)
        if len(decoded) != 12:
            raise ValueError("nonce must decode to 12 bytes")
        return value

    @field_validator("ciphertext")
    @classmethod
    def ciphertext_must_be_base64(cls, value: str) -> str:
        _decode_base64(value)
        return value


class EncryptedMessageOut(BaseModel):
    """Response representation — uses 'from' as the JSON key."""

    id: str
    from_id: str = Field(..., alias="from", serialization_alias="from")
    to: str
    nonce: str
    ciphertext: str
    timestamp: str

    model_config = ConfigDict(populate_by_name=True)


def _decode_base64(value: str) -> bytes:
    try:
        return b64decode(value, validate=True)
    except Exception as exc:
        raise ValueError("field must be base64") from exc
