from fastapi import FastAPI, Depends
from pydantic import BaseModel
import os
import logging
import time

app = FastAPI(title="WWT Platform Lab - FastAPI Service")

logging.basicConfig(level=logging.INFO)
logger = logging.getLogger("fastapi-app")

class Message(BaseModel):
    message: str

@app.get("/health")
def health():
    return {"status": "ok", "service": "fastapi-app", "timestamp": time.time()}

@app.post("/publish")
def publish(msg: Message):
    # In a real system, this would publish to RabbitMQ
    logger.info(f"Received message to publish: {msg.message}")
    return {"status": "queued", "message": msg.message}

@app.get("/config")
def config():
    return {
        "mongo_uri": os.getenv("MONGO_URI", "not-set"),
        "rabbitmq_host": os.getenv("RABBITMQ_HOST", "not-set"),
        "postgres_host": os.getenv("POSTGRES_HOST", "not-set"),
        "solr_url": os.getenv("SOLR_URL", "not-set")
    }
