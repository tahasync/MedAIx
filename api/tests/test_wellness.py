"""Sprint 4 daily wellness log API tests."""

from datetime import datetime, timedelta, timezone
import os

import pytest
from fastapi import Depends
from fastapi.testclient import TestClient
from sqlalchemy.orm import Session

# Keep the test suite away from any developer-configured database URL before
# importing the database module (which also reads local .env files).
os.environ.setdefault("DATABASE_URL", "sqlite:///./test_medaix.db")

import auth  # noqa: E402
import database  # noqa: E402
import main as main_module
from database import SessionLocal, get_db  # noqa: E402
from main import app  # noqa: E402
from models import User, WellnessLog  # noqa: E402


@pytest.fixture(autouse=True)
def _signed_in_user():
    def _user(db: Session = Depends(get_db)) -> User:
        user = db.query(User).filter(User.supabase_uid == "test-user").one_or_none()
        if user is None:
            user = User(supabase_uid="test-user")
            db.add(user)
            db.commit()
        return user

    app.dependency_overrides[auth.get_current_user] = _user
    yield
    app.dependency_overrides.pop(auth.get_current_user, None)


@pytest.fixture
def client() -> TestClient:
    return TestClient(app)


@pytest.fixture
def wellness_user():
    db: Session = SessionLocal()
    user = db.query(User).filter(User.supabase_uid == "test-user").one_or_none()
    if user is None:
        user = User(supabase_uid="test-user")
        db.add(user)
        db.commit()
        db.refresh(user)
    db.query(WellnessLog).filter(WellnessLog.user_id == user.id).delete()
    old_weight, old_conditions = user.weight, user.conditions
    user.weight = None
    user.conditions = None
    db.commit()
    try:
        yield user
    finally:
        db.query(WellnessLog).filter(WellnessLog.user_id == user.id).delete()
        user.weight, user.conditions = old_weight, old_conditions
        db.commit()
        db.close()


def _entry(**overrides: object) -> dict[str, object]:
    return {
        "client_id": "entry-1",
        "type": "water",
        "value": 250,
        "occurred_at": datetime.now(timezone.utc).isoformat(),
        "timezone_offset_minutes": 0,
        **overrides,
    }


def test_get_wellness_day_returns_empty_totals_goals_and_tip(
    client: TestClient,
    wellness_user: User,
) -> None:
    response = client.get("/wellness/log")

    assert response.status_code == 200
    body = response.json()
    assert body["water_ml"] == 0
    assert body["water_goal_ml"] == 2100
    assert body["steps"] == 0
    assert body["step_goal"] == 6000
    assert body["exercise_label"] is None
    assert body["daily_tip"]
    assert body["checkin"] is None
    assert body["sleep_minutes"] is None


def test_checkin_and_sleep_latest_values_are_returned_without_changing_score(
    client: TestClient, wellness_user: User
) -> None:
    first = client.post("/wellness/log", json=_entry(
        client_id="checkin-1", type="checkin", value=2, note="A note",
    ))
    second = client.post("/wellness/log", json=_entry(
        client_id="checkin-2", type="checkin", value=4, note="Latest",
    ))
    sleep = client.post("/wellness/log", json=_entry(
        client_id="sleep-1", type="sleep", value=420,
    ))

    assert first.status_code == second.status_code == sleep.status_code == 200
    assert sleep.json()["checkin"] == {"score": 4, "note": "Latest"}
    assert sleep.json()["sleep_minutes"] == 420
    assert "habit_score" not in sleep.json()


@pytest.mark.parametrize("value", [0, 6, True, "2", 10**30])
def test_checkin_rejects_invalid_values(client: TestClient, value: object) -> None:
    response = client.post("/wellness/log", json=_entry(
        type="checkin", value=value, note="private input",
    ))
    assert response.status_code == 422
    assert "private input" not in response.text


def test_checkin_note_is_length_limited_and_control_characters_are_removed(
    client: TestClient,
) -> None:
    response = client.post("/wellness/log", json=_entry(
        type="checkin", value=1, note="Reach\u202e out\u0000 to someone",
    ))
    assert response.status_code == 200
    assert response.json()["checkin"]["note"] == "Reach out to someone"
    too_long = client.post("/wellness/log", json=_entry(
        client_id="checkin-long", type="checkin", value=1, note="x" * 201,
    ))
    assert too_long.status_code == 422
    assert "x" * 201 not in too_long.text


def test_note_is_rejected_for_non_checkin(client: TestClient) -> None:
    response = client.post("/wellness/log", json=_entry(note="private"))
    assert response.status_code == 422
    assert "private" not in response.text


def test_deleting_latest_checkin_reveals_previous_value(
    client: TestClient, wellness_user: User
) -> None:
    client.post("/wellness/log", json=_entry(client_id="checkin-old", type="checkin", value=2))
    client.post("/wellness/log", json=_entry(client_id="checkin-new", type="checkin", value=5))
    deleted = client.delete("/wellness/log/checkin-new")
    assert deleted.status_code == 200
    assert deleted.json()["checkin"] == {"score": 2, "note": None}


def test_water_entries_accumulate_and_replay_is_idempotent(
    client: TestClient,
    wellness_user: User,
) -> None:
    first = client.post("/wellness/log", json=_entry())
    replay = client.post("/wellness/log", json=_entry())
    second = client.post(
        "/wellness/log",
        json=_entry(client_id="entry-2", value=500),
    )

    assert first.status_code == 200
    assert replay.status_code == 200
    assert second.status_code == 200
    assert first.json()["water_ml"] == 250
    assert replay.json()["water_ml"] == 250
    assert second.json()["water_ml"] == 750
    db: Session = SessionLocal()
    try:
        assert len(
            db.query(WellnessLog).filter_by(user_id=wellness_user.id).all()
        ) == 2
    finally:
        db.close()


def test_steps_and_exercise_are_saved_with_daily_totals(
    client: TestClient,
    wellness_user: User,
) -> None:
    steps = client.post(
        "/wellness/log",
        json=_entry(client_id="steps-1", type="steps", value=1200, label=None),
    )
    exercise = client.post(
        "/wellness/log",
        json=_entry(
            client_id="exercise-1",
            type="exercise",
            value=15,
            label="Walk",
        ),
    )

    assert steps.status_code == 200
    assert steps.json()["steps"] == 1200
    assert exercise.status_code == 200
    assert exercise.json()["exercise_label"] == "Walk"
    assert exercise.json()["exercise_minutes"] == 15


def test_profile_weight_and_conditions_set_cautious_starting_goals(
    client: TestClient,
    wellness_user: User,
) -> None:
    db: Session = SessionLocal()
    user = db.query(User).filter(User.id == wellness_user.id).one()
    user.weight = 70
    user.conditions = "Arthritis"
    db.commit()
    db.close()

    body = client.get("/wellness/log").json()

    assert body["water_goal_ml"] == 2100
    assert "saved weight" in body["water_goal_note"]
    assert body["step_goal"] == 4000
    assert "saved condition" in body["step_goal_note"]


@pytest.mark.parametrize(
    "condition",
    ["chronic kidney disease", "dialysis", "heart failure", "fluid restriction"],
)
def test_fluid_restriction_conditions_suppress_water_estimate(
    client: TestClient,
    wellness_user: User,
    condition: str,
) -> None:
    db: Session = SessionLocal()
    user = db.query(User).filter(User.id == wellness_user.id).one()
    user.weight = 70
    user.conditions = condition
    db.commit()
    db.close()

    body = client.get("/wellness/log").json()

    assert body["water_goal_ml"] is None
    assert "clinician" in body["water_goal_note"]
    assert "clinician" in body["daily_tip"]


def test_client_local_day_window_handles_utc_midnight(
    client: TestClient,
    wellness_user: User,
    monkeypatch: pytest.MonkeyPatch,
) -> None:
    frozen_now = datetime(2026, 10, 26, 1, 0)
    monkeypatch.setattr(main_module, "utc_now", lambda: frozen_now)
    occurred = datetime(2026, 10, 25, 21, 0, tzinfo=timezone.utc)

    response = client.post(
        "/wellness/log",
        json=_entry(
            client_id="late-pakistan-water",
            occurred_at=occurred.isoformat(),
            timezone_offset_minutes=300,
        ),
    )

    assert response.status_code == 200
    assert response.json()["date"] == "2026-10-26"
    assert response.json()["water_ml"] == 250


@pytest.mark.parametrize(
    ("kind", "value"),
    [("water", 2001), ("steps", 50001), ("exercise", 481)],
)
def test_wellness_rejects_unreasonable_single_entries(
    client: TestClient,
    wellness_user: User,
    kind: str,
    value: int,
) -> None:
    response = client.post(
        "/wellness/log",
        json=_entry(client_id=f"invalid-{kind}", type=kind, value=value),
    )

    assert response.status_code == 422
    assert response.json()["detail"] == "Check the habit entry and try again."


@pytest.mark.parametrize("value", ["5", True, 10**12, 1.5])
def test_wellness_requires_strict_bounded_integer_values(
    client: TestClient,
    wellness_user: User,
    value: object,
) -> None:
    response = client.post(
        "/wellness/log",
        json=_entry(client_id=f"strict-{value}", value=value),
    )

    assert response.status_code == 422
    assert response.json()["detail"] == "Check the habit entry and try again."


@pytest.mark.parametrize("days", [-91, 2])
def test_wellness_rejects_dates_outside_the_allowed_window(
    client: TestClient,
    wellness_user: User,
    days: int,
) -> None:
    occurred = datetime.now(timezone.utc).replace(microsecond=0) + timedelta(days=days)
    response = client.post(
        "/wellness/log",
        json=_entry(
            client_id=f"date-window-{days}",
            occurred_at=occurred.isoformat(),
        ),
    )

    assert response.status_code == 422
    assert response.json()["detail"] == "Check the habit entry and try again."


def test_wellness_enforces_daily_total_cap(
    client: TestClient,
    wellness_user: User,
) -> None:
    for index in range(3):
        response = client.post(
            "/wellness/log",
            json=_entry(client_id=f"water-cap-{index}", value=2000),
        )
        assert response.status_code == 200

    rejected = client.post(
        "/wellness/log",
        json=_entry(client_id="water-cap-overflow", value=1),
    )

    assert rejected.status_code == 422
    assert rejected.json()["detail"] == "That entry would exceed the daily tracking limit."


def test_wellness_week_returns_seven_ordered_days_and_empty_day_totals(
    client: TestClient,
    wellness_user: User,
) -> None:
    today = main_module.utc_now().date()
    timezone_offset = 300
    local_day = today - timedelta(days=2)
    happened = datetime.combine(local_day, datetime.min.time()).replace(
        tzinfo=timezone.utc
    ) + timedelta(hours=8)
    saved = client.post(
        "/wellness/log",
        json=_entry(
            client_id="week-water-entry",
            occurred_at=happened.isoformat(),
            timezone_offset_minutes=timezone_offset,
        ),
    )

    response = client.get(
        "/wellness/week",
        params={"end": today.isoformat(), "timezone_offset_minutes": timezone_offset},
    )

    assert saved.status_code == 200
    assert response.status_code == 200
    days = response.json()["days"]
    assert len(days) == 7
    assert [day["date"] for day in days] == [
        (today - timedelta(days=6 - index)).isoformat() for index in range(7)
    ]
    assert days[4]["water_ml"] == 250
    assert days[0]["water_ml"] == 0
    assert days[0]["steps"] == 0
    assert days[0]["exercise_label"] is None


def test_wellness_week_does_not_include_another_users_logs(
    client: TestClient,
    wellness_user: User,
) -> None:
    db: Session = SessionLocal()
    other = User(supabase_uid="other-week-user")
    db.add(other)
    db.commit()
    db.refresh(other)
    db.add(
        WellnessLog(
            user_id=other.id,
            log_type="water",
            value=250,
            client_id="other-week-entry",
            logged_at=main_module.utc_now(),
        )
    )
    db.commit()
    db.close()

    response = client.get("/wellness/week")

    assert response.status_code == 200
    assert response.json()["days"][-1]["water_ml"] == 0


@pytest.mark.parametrize(
    "params",
    [
        {"end": "2099-01-03"},
        {"end": (main_module.utc_now().date() - timedelta(days=85)).isoformat()},
        {"end": main_module.utc_now().date().isoformat(), "timezone_offset_minutes": 841},
    ],
)
def test_wellness_week_rejects_dates_or_offsets_outside_the_allowed_window(
    client: TestClient,
    wellness_user: User,
    params: dict[str, object],
) -> None:
    response = client.get("/wellness/week", params=params)

    assert response.status_code == 422
    assert response.json()["detail"] == "Choose a valid week in the allowed window."


def test_wellness_week_requires_authentication(
    client: TestClient,
    wellness_user: User,
) -> None:
    app.dependency_overrides.pop(auth.get_current_user, None)
    try:
        response = client.get("/wellness/week")
    finally:
        # The autouse fixture normally owns this override for the rest of the
        # test; restoring it keeps dependency state isolated.
        app.dependency_overrides[auth.get_current_user] = lambda: wellness_user

    assert response.status_code == 401


def test_wellness_delete_removes_only_the_callers_entry_and_returns_totals(
    client: TestClient,
    wellness_user: User,
) -> None:
    first = client.post("/wellness/log", json=_entry(client_id="undo-own-1"))
    second = client.post(
        "/wellness/log",
        json=_entry(client_id="undo-own-2", value=500),
    )
    assert first.status_code == 200
    assert second.status_code == 200

    deleted = client.delete(
        "/wellness/log/undo-own-1",
        params={"timezone_offset_minutes": 0},
    )
    repeated = client.delete(
        "/wellness/log/undo-own-1",
        params={"timezone_offset_minutes": 0},
    )

    assert deleted.status_code == 200
    assert deleted.json()["water_ml"] == 500
    assert repeated.status_code == 404
    assert repeated.json()["detail"] == "That wellness entry could not be found."
    db: Session = SessionLocal()
    try:
        remaining = db.query(WellnessLog).filter_by(user_id=wellness_user.id).all()
        assert [entry.client_id for entry in remaining] == ["undo-own-2"]
    finally:
        db.close()


def test_wellness_delete_hides_entries_owned_by_another_user(
    client: TestClient,
    wellness_user: User,
) -> None:
    db: Session = SessionLocal()
    other = User(supabase_uid="other-wellness-user")
    db.add(other)
    db.commit()
    db.refresh(other)
    db.add(
        WellnessLog(
            user_id=other.id,
            log_type="water",
            value=250,
            client_id="other-user-entry",
            logged_at=main_module.utc_now(),
        )
    )
    db.commit()
    other_id = other.id
    db.close()

    response = client.delete("/wellness/log/other-user-entry")

    assert response.status_code == 404
    assert response.json()["detail"] == "That wellness entry could not be found."
    db = SessionLocal()
    try:
        assert (
            db.query(WellnessLog)
            .filter_by(user_id=other_id, client_id="other-user-entry")
            .count()
            == 1
        )
    finally:
        db.close()


def test_imported_steps_replace_the_same_daily_entry_without_double_counting(
    client: TestClient,
    wellness_user: User,
) -> None:
    day = datetime.now(timezone.utc).date().isoformat()
    first = client.put(
        f"/wellness/imported-steps/{day}",
        json={"steps": 1200, "timezone_offset_minutes": 0},
    )
    replacement = client.put(
        f"/wellness/imported-steps/{day}",
        json={"steps": 1800, "timezone_offset_minutes": 0},
    )

    assert first.status_code == 200
    assert first.json()["steps"] == 1200
    assert replacement.status_code == 200
    assert replacement.json()["steps"] == 1800
    db: Session = SessionLocal()
    try:
        rows = (
            db.query(WellnessLog)
            .filter(WellnessLog.user_id == wellness_user.id)
            .all()
        )
        assert len(rows) == 1
        assert rows[0].client_id == f"hc-steps-{day}"
        assert rows[0].value == 1800
    finally:
        db.close()


def test_imported_steps_zero_removes_only_the_imported_entry(
    client: TestClient,
) -> None:
    day = datetime.now(timezone.utc).date().isoformat()
    client.post(
        "/wellness/log",
        json=_entry(client_id="manual-steps", type="steps", value=400),
    )
    client.put(
        f"/wellness/imported-steps/{day}",
        json={"steps": 1200, "timezone_offset_minutes": 0},
    )

    response = client.put(
        f"/wellness/imported-steps/{day}",
        json={"steps": 0, "timezone_offset_minutes": 0},
    )

    assert response.status_code == 200
    assert response.json()["steps"] == 400


def test_imported_sleep_replaces_the_daily_entry_and_zero_deletes_it(
    client: TestClient,
    wellness_user: User,
) -> None:
    day = datetime.now(timezone.utc).date().isoformat()
    first = client.put(
        f"/wellness/imported-sleep/{day}",
        json={"minutes": 420, "source": "Watch · Samsung Health"},
    )
    replacement = client.put(
        f"/wellness/imported-sleep/{day}",
        json={"minutes": 480, "source": "Health Connect"},
    )

    assert first.status_code == 200
    assert first.json()["sleep_minutes"] == 420
    assert replacement.status_code == 200
    assert replacement.json()["sleep_minutes"] == 480
    db: Session = SessionLocal()
    try:
        rows = (
            db.query(WellnessLog)
            .filter(WellnessLog.user_id == wellness_user.id)
            .all()
        )
        assert len(rows) == 1
        assert rows[0].client_id == f"hc-sleep-{day}"
        assert rows[0].value == 480
        assert rows[0].label == "Health Connect"
    finally:
        db.close()

    deleted = client.put(
        f"/wellness/imported-sleep/{day}",
        json={"minutes": 0, "source": None},
    )

    assert deleted.status_code == 200
    assert deleted.json()["sleep_minutes"] is None


def test_workout_client_id_is_idempotent(client: TestClient) -> None:
    entry = _entry(
        client_id="hc-workout-test-record",
        type="exercise",
        value=35,
        label="Cycling",
    )

    first = client.post("/wellness/log", json=entry)
    replay = client.post("/wellness/log", json=entry)

    assert first.status_code == 200
    assert replay.status_code == 200
    assert first.json()["exercise_minutes"] == 35
    assert replay.json()["exercise_minutes"] == 35


def test_delete_imported_health_removes_all_health_connect_rows(
    client: TestClient,
    wellness_user: User,
) -> None:
    day = datetime.now(timezone.utc).date().isoformat()
    client.put(
        f"/wellness/imported-steps/{day}",
        json={"steps": 1200, "timezone_offset_minutes": 0},
    )
    client.put(
        f"/wellness/imported-sleep/{day}",
        json={"minutes": 420},
    )
    client.post(
        "/wellness/log",
        json=_entry(
            client_id="hc-workout-test-cleanup",
            type="exercise",
            value=25,
            label="Run",
        ),
    )
    client.post(
        "/wellness/log",
        json=_entry(client_id="manual-water", type="water", value=250),
    )

    response = client.delete("/wellness/imported-health")

    assert response.status_code == 200
    assert response.json() == {"deleted": True, "count": 3}
    db: Session = SessionLocal()
    try:
        rows = db.query(WellnessLog).filter_by(user_id=wellness_user.id).all()
        assert [row.client_id for row in rows] == ["manual-water"]
    finally:
        db.close()


def test_delete_imported_steps_is_scoped_to_the_signed_in_user(
    client: TestClient,
    wellness_user: User,
) -> None:
    day = datetime.now(timezone.utc).date().isoformat()
    client.put(
        f"/wellness/imported-steps/{day}",
        json={"steps": 1200, "timezone_offset_minutes": 0},
    )
    db: Session = SessionLocal()
    other_user = User(supabase_uid="other-import-user")
    db.add(other_user)
    db.commit()
    db.refresh(other_user)
    db.add(
        WellnessLog(
            user_id=other_user.id,
            log_type="steps",
            value=900,
            target=None,
            label=None,
            note=None,
            client_id=f"hc-steps-{day}",
            logged_at=datetime.now(timezone.utc).replace(tzinfo=None),
        )
    )
    db.commit()
    other_id = other_user.id
    db.close()

    response = client.delete("/wellness/imported-steps")

    assert response.status_code == 200
    assert response.json() == {"deleted": True, "count": 1}
    db = SessionLocal()
    try:
        assert db.query(WellnessLog).filter_by(
            user_id=wellness_user.id,
            client_id=f"hc-steps-{day}",
        ).one_or_none() is None
        assert db.query(WellnessLog).filter_by(
            user_id=other_id,
            client_id=f"hc-steps-{day}",
        ).one_or_none() is not None
    finally:
        db.close()


def test_imported_steps_rejects_invalid_day_or_total(
    client: TestClient,
) -> None:
    too_far = (datetime.now(timezone.utc).date() + timedelta(days=3)).isoformat()
    future = client.put(
        f"/wellness/imported-steps/{too_far}",
        json={"steps": 100, "timezone_offset_minutes": 0},
    )
    invalid = client.put(
        "/wellness/imported-steps/not-a-day",
        json={"steps": -1, "timezone_offset_minutes": 0},
    )

    assert future.status_code == 422
    assert invalid.status_code == 422


def test_imported_steps_requires_authentication(client: TestClient) -> None:
    app.dependency_overrides.pop(auth.get_current_user, None)
    day = datetime.now(timezone.utc).date().isoformat()

    response = client.put(
        f"/wellness/imported-steps/{day}",
        json={"steps": 100, "timezone_offset_minutes": 0},
    )

    assert response.status_code == 401
