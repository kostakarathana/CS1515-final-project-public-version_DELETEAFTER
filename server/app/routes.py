from fastapi import APIRouter

from app.models import EncryptedMessage, EncryptedMessageOut
from app.store import MessageStore

router = APIRouter()
store = MessageStore()


@router.get("/health")
def health() -> dict:
    return {"status": "ok"}


@router.post("/messages", status_code=201)
def post_message(message: EncryptedMessage) -> dict:
    store.add(message)
    return {"status": "stored", "id": message.id}


@router.get("/messages/{recipient}")
def get_messages(recipient: str) -> list[EncryptedMessageOut]:
    messages = store.get_for_recipient(recipient)
    return _serialize_messages(messages)


@router.get("/debug/messages")
def get_debug_messages() -> list[EncryptedMessageOut]:
    """Return stored relay envelopes for inspection."""
    return _serialize_messages(store.all_messages())


def _serialize_messages(messages: list[EncryptedMessage]) -> list[EncryptedMessageOut]:
    return [
        EncryptedMessageOut(
            id=m.id,
            from_id=m.from_id,
            to=m.to,
            nonce=m.nonce,
            ciphertext=m.ciphertext,
            timestamp=m.timestamp,
        )
        for m in messages
    ]
