from fastapi import FastAPI
from pydantic import BaseModel

app = FastAPI(title="Notification Service")


class Notification(BaseModel):
    user_id: int
    email: str
    message: str


@app.post("/notify/")
async def send_notification(notification: Notification):
    print(f"Sending notification to {notification.email}: {notification.message}")
    return {"status": "sent", "notification": notification.model_dump()}
