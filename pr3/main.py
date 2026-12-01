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
