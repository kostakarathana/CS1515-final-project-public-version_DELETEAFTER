from collections import defaultdict

from app.models import EncryptedMessage


class MessageStore:
    """In-memory message store keyed by recipient.

    Messages are appended per-recipient, returned on retrieval, and retained
    until the process exits.
    """

    def __init__(self) -> None:
        self._messages: dict[str, list[EncryptedMessage]] = defaultdict(list)

    def add(self, message: EncryptedMessage) -> None:
        self._messages[message.to].append(message)

    def get_for_recipient(self, recipient: str) -> list[EncryptedMessage]:
        return list(self._messages.get(recipient, []))

    def all_messages(self) -> list[EncryptedMessage]:
        return [message for messages in self._messages.values() for message in messages]
