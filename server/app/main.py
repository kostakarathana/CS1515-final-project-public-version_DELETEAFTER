from fastapi import FastAPI

from app.routes import router

app = FastAPI(
    title="OffGrid Relay",
    description="Untrusted relay server — stores and forwards ciphertext only.",
    version="0.1.0",
)
app.include_router(router)
