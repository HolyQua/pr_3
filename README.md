Практическое занятие №3. FastAPI, Postman, интеграции
Цель: освоить создание REST-сервиса на FastAPI с CRUD-операциями, тестирование через HTTP-клиент и интеграцию с внешним сервисом через httpx.AsyncClient.

Среда: Python 3.10+, FastAPI, Uvicorn, httpx. ОС: Windows 11 + Git Bash. Автоматизация — bash-скрипт pr3.sh (создание структуры, venv, запуск сервисов, прогон всех запросов через curl, сбор логов).

Ход работы
1. Структура проекта pr3/:

main.py — User Service (порт 8000);

notify_service.py — Notification Service (порт 8001);

venv/ — виртуальное окружение с fastapi, uvicorn, httpx.

2. Реализованные эндпоинты User Service:

Метод	Путь	Назначение	Код
GET	/	корневой, проверка работоспособности	200
GET	/health	health-check с timestamp	200
POST	/users/	создание пользователя + отправка приветствия в Notification Service	201
GET	/users/	список (skip, limit, min_age — Задание 1)	200
GET	/users/{user_id}	получение по ID	200
PUT	/users/{user_id}	обновление	200
DELETE	/users/{user_id}	удаление	200
3. Модели Pydantic:

UserCreate — name: str, email: str, age: int;

User(UserCreate) — расширен id: int, created_at: datetime, is_active: bool;

Notification — user_id: int, email: str, message: str.

4. Интеграция с Notification Service. В обработчике POST /users/ после сохранения пользователя выполняется асинхронный POST на http://localhost:8001/notify/:

python
async with httpx.AsyncClient() as client:
    try:
        await client.post(
            "http://localhost:8001/notify/",
            json=Notification(
                user_id=new_user.id,
                email=new_user.email,
                message=f"Welcome, {new_user.name}!",
            ).model_dump(),
            timeout=5.0,
        )
    except httpx.RequestError:
        print(f"Failed to send notification for user {new_user.id}")
Ключевое решение: ошибка уведомления не прерывает создание пользователя (graceful degradation) — сервис уведомлений не критичен для основного сценария, его сбой логируется, но не влияет на ответ клиенту.

5. Проверка работы (вывод pr3.sh):

text
===== 1. GET / =====
{"message":"User Service is running!","docs":"/docs"}

===== 2. POST /users/ (John) =====
{"name":"John Doe","email":"john@example.com","age":25,"id":1,"created_at":"2026-12-01T11:44:21","is_active":true}

===== 3. POST /users/ (Alice, 40) =====
{"name":"Alice","email":"alice@example.com","age":40,"id":2,"created_at":"2026-12-01T11:44:21","is_active":true}

===== 4. GET /users/ (все) =====
[{"name":"John Doe",...,"id":1,...},{"name":"Alice",...,"id":2,...}]

===== 5. GET /users/?min_age=30 (Задание 1) =====
[{"name":"Alice","email":"alice@example.com","age":40,"id":2,...}]

===== 6. PUT /users/1 =====
{"name":"John Updated","email":"john.updated@example.com","age":30,"id":1,...}

===== 7. DELETE /users/2 =====
{"message":"User 2 deleted successfully"}

===== 8. Лог Notification Service =====
INFO:     Started server process [10760]
INFO:     Application startup complete.
INFO:     Uvicorn running on http://127.0.0.1:8001
Sending notification to john@example.com: Welcome, John Doe!
INFO:     127.0.0.1:51439 - "POST /notify/ HTTP/1.1" 200 OK
Sending notification to alice@example.com: Welcome, Alice!
INFO:     127.0.0.1:51442 - "POST /notify/ HTTP/1.1" 200 OK
6. Задание 1 (фильтрация по min_age). В GET /users/ добавлен опциональный параметр min_age: Optional[int] = None. Логика:

python
users = list(users_db.values())
if min_age is not None:
    users = [u for u in users if u.age > min_age]
return users[skip:skip + limit]
При запросе GET /users/?min_age=30 вернулся только Alice (40 > 30), John (25 лет) отфильтрован — подтверждено блоком 5.

7. Swagger. Автогенерируемая документация http://127.0.0.1:8000/docs отображает все 7 эндпоинтов, включая параметр min_age в GET /users/.

Вывод
В ходе работы:

создан REST-сервис на FastAPI с полным CRUD и in-memory хранилищем;

реализована интеграция с внешним Notification Service через httpx.AsyncClient с отказоустойчивой обработкой ошибок;

проверка автоматизирована через curl: подтверждены статусы 201 при создании, 200 при чтении/обновлении/удалении;

Задание 1 выполнено: фильтрация по min_age подтверждена практическим запросом;

интеграция подтверждена логами Notification Service (2 уведомления, оба 200 OK).

Полученные навыки: создание асинхронных эндпоинтов FastAPI, валидация через Pydantic, межсервисное взаимодействие через httpx, отказоустойчивая обработка внешних вызовов.
