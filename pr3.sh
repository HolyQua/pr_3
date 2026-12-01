#!/usr/bin/env bash
set -e
ROOT="$(pwd)/pr3"
mkdir -p "$ROOT"
cd "$ROOT"

# ---------- main.py: User Service с CRUD + интеграцией + min_age ----------
cat > main.py <<'PY'
from datetime import datetime
from typing import List, Optional

import httpx
from fastapi import FastAPI, HTTPException
from pydantic import BaseModel

app = FastAPI(title="User Service")


class UserCreate(BaseModel):
    name: str
    email: str
    age: int


class User(UserCreate):
    id: int
    created_at: datetime
    is_active: bool


class Notification(BaseModel):
    user_id: int
    email: str
    message: str


users_db: dict[int, User] = {}
next_user_id = 1


@app.get("/")
async def root():
    return {"message": "User Service is running!", "docs": "/docs"}


@app.get("/health")
async def health_check():
    return {"status": "healthy", "timestamp": datetime.now().isoformat()}


@app.post("/users/", response_model=User, status_code=201)
async def create_user(user: UserCreate):
    global next_user_id
    for existing in users_db.values():
        if existing.email == user.email:
            raise HTTPException(status_code=400, detail="Email already registered")
    new_user = User(
        id=next_user_id, name=user.name, email=user.email, age=user.age,
        created_at=datetime.now(), is_active=True,
    )
    users_db[next_user_id] = new_user
    next_user_id += 1
    async with httpx.AsyncClient() as client:
        try:
            await client.post(
                "http://localhost:8001/notify/",
                json=Notification(
                    user_id=new_user.id, email=new_user.email,
                    message=f"Welcome, {new_user.name}!",
                ).model_dump(),
                timeout=5.0,
            )
        except httpx.RequestError:
            print(f"Failed to send notification for user {new_user.id}")
    return new_user


@app.get("/users/", response_model=List[User])
async def get_users(skip: int = 0, limit: int = 10, min_age: Optional[int] = None):
    users = list(users_db.values())
    if min_age is not None:                       # Задание 1
        users = [u for u in users if u.age > min_age]
    return users[skip:skip + limit]


@app.get("/users/{user_id}", response_model=User)
async def get_user(user_id: int):
    if user_id not in users_db:
        raise HTTPException(status_code=404, detail="User not found")
    return users_db[user_id]


@app.put("/users/{user_id}", response_model=User)
async def update_user(user_id: int, user: UserCreate):
    if user_id not in users_db:
        raise HTTPException(status_code=404, detail="User not found")
    u = users_db[user_id]
    u.name, u.email, u.age = user.name, user.email, user.age
    return u


@app.delete("/users/{user_id}")
async def delete_user(user_id: int):
    if user_id not in users_db:
        raise HTTPException(status_code=404, detail="User not found")
    del users_db[user_id]
    return {"message": f"User {user_id} deleted successfully"}
PY

# ---------- notify_service.py ----------
cat > notify_service.py <<'PY'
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
PY

# ---------- venv + зависимости ----------
python -m venv venv
# shellcheck disable=SC1091
source venv/Scripts/activate   # Windows Git Bash: source venv/Scripts/activate
python -m pip install -q fastapi uvicorn httpx

# ---------- запуск сервисов ----------
PYTHONUNBUFFERED=1 python -u -m uvicorn main:app --port 8000 --log-level info >us.log 2>&1 &
US_PID=$!
PYTHONUNBUFFERED=1 python -u -m uvicorn notify_service:app --port 8001 --log-level info >ns.log 2>&1 &
NS_PID=$!
trap 'kill $US_PID $NS_PID 2>/dev/null || true' EXIT
sleep 6

echo "===== 1. GET / ====="
curl -s http://127.0.0.1:8000/

echo; echo "===== 2. POST /users/ (John) ====="
curl -s -X POST http://127.0.0.1:8000/users/ \
  -H "Content-Type: application/json" \
  -d '{"name":"John Doe","email":"john@example.com","age":25}'

echo; echo "===== 3. POST /users/ (Alice, 40) ====="
curl -s -X POST http://127.0.0.1:8000/users/ \
  -H "Content-Type: application/json" \
  -d '{"name":"Alice","email":"alice@example.com","age":40}'

echo; echo "===== 4. GET /users/ (все) ====="
curl -s http://127.0.0.1:8000/users/

echo; echo "===== 5. GET /users/?min_age=30 (Задание 1) ====="
curl -s "http://127.0.0.1:8000/users/?min_age=30"

echo; echo "===== 6. PUT /users/1 ====="
curl -s -X PUT http://127.0.0.1:8000/users/1 \
  -H "Content-Type: application/json" \
  -d '{"name":"John Updated","email":"john.updated@example.com","age":30}'

echo; echo "===== 7. DELETE /users/2 ====="
curl -s -X DELETE http://127.0.0.1:8000/users/2

echo; echo "===== 8. Лог Notification Service (должны быть 2 уведомления) ====="
sleep 1; cat ns.log

echo; echo "Готово. Swagger: http://127.0.0.1:8000/docs (сервисы уже остановлены)"