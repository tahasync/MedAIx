"""The UID expand migration keeps legacy rows intact and can be repeated."""

import pytest
from sqlalchemy import create_engine, text

from database import add_missing_user_columns, migrate_auth_uid


@pytest.mark.parametrize(
    ("initial_columns", "insert_sql", "expected_row", "backfilled"),
    [
        (
            "supabase_uid VARCHAR",
            "INSERT INTO users (id, supabase_uid) VALUES (1, 'legacy-supabase')",
            ("legacy-supabase", None, "legacy-supabase"),
            1,
        ),
        (
            "firebase_uid VARCHAR",
            "INSERT INTO users (id, firebase_uid) VALUES (1, 'existing-firebase')",
            (None, "existing-firebase", "existing-firebase"),
            1,
        ),
        (
            "auth_uid VARCHAR",
            "INSERT INTO users (id, auth_uid) VALUES (1, 'existing-neutral')",
            (None, None, "existing-neutral"),
            0,
        ),
        (
            "firebase_uid VARCHAR, supabase_uid VARCHAR",
            "INSERT INTO users (id, supabase_uid, firebase_uid) "
            "VALUES (1, 'legacy-supabase', 'existing-firebase')",
            ("legacy-supabase", "existing-firebase", "existing-firebase"),
            1,
        ),
    ],
)
def test_auth_uid_migration_preserves_existing_columns(
    tmp_path, initial_columns, insert_sql, expected_row, backfilled
):
    engine = create_engine(f"sqlite:///{tmp_path / 'users.db'}")
    with engine.begin() as connection:
        connection.execute(
            text(f"CREATE TABLE users (id INTEGER PRIMARY KEY, {initial_columns})")
        )
        connection.execute(text(insert_sql))

    add_missing_user_columns(bind=engine)
    assert migrate_auth_uid(bind=engine) == backfilled
    assert migrate_auth_uid(bind=engine) == 0

    with engine.connect() as connection:
        row = connection.execute(
            text("SELECT supabase_uid, firebase_uid, auth_uid FROM users WHERE id=1")
        ).one()
    assert tuple(row) == expected_row
    engine.dispose()
