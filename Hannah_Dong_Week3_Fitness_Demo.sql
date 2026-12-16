-- Hannah Dong | DH 5160 | Week 3: Fitness tracker
-- PORTFOLIO RECONSTRUCTION, not the original submission.
-- Run once in an empty SQLite database. This classroom demo reproduces the
-- recorded table sizes, user totals, activity frequencies and workout averages.
-- The screenshots do not identify individual events or ages. Row-level
-- assignments, ages, dates and durations below are synthetic examples.

PRAGMA foreign_keys = ON;

CREATE TABLE users (
    id INTEGER PRIMARY KEY,
    name TEXT NOT NULL,
    age INTEGER,
    gender TEXT
);

CREATE TABLE activities (
    id INTEGER PRIMARY KEY,
    user_id INTEGER NOT NULL REFERENCES users(id),
    activity_date TEXT,
    activity_type TEXT,
    duration_minutes INTEGER,
    calories_burned INTEGER
);

CREATE TABLE workouts (
    id INTEGER PRIMARY KEY,
    user_id INTEGER NOT NULL REFERENCES users(id),
    workout_date TEXT,
    workout_type TEXT,
    intensity INTEGER
);

INSERT INTO users VALUES
    (1, 'Maya Chen', 27, 'Female'),
    (2, 'Daniel Ruiz', 35, 'Male'),
    (3, 'Aisha Patel', 51, 'Female'),
    (4, 'Marcus Johnson', 47, 'Male'),
    (5, 'Sofia Kim', 38, 'Female'),
    (6, 'Jordan Lee', 42, 'Nonbinary');

INSERT INTO activities VALUES
    (1,  1, '2026-09-01', 'Walking',           40, 180),
    (2,  1, '2026-09-03', 'Cycling',           50, 350),
    (3,  2, '2026-09-01', 'Walking',           30, 140),
    (4,  2, '2026-09-03', 'Running',           35, 360),
    (5,  2, '2026-09-05', 'Cycling',           30, 230),
    (6,  3, '2026-09-02', 'Walking',           45, 210),
    (7,  3, '2026-09-06', 'Swimming',          60, 500),
    (8,  4, '2026-09-01', 'Strength Training', 50, 300),
    (9,  4, '2026-09-05', 'Walking',           50, 220),
    (10, 5, '2026-09-01', 'Running',           50, 470),
    (11, 5, '2026-09-02', 'Cycling',           45, 330),
    (12, 5, '2026-09-04', 'Walking',           40, 180);

INSERT INTO workouts VALUES
    (1, 1, '2026-09-01', 'Cardio', 6),
    (2, 1, '2026-09-03', 'Cycling', 7),
    (3, 2, '2026-09-03', 'Running', 7),
    (4, 2, '2026-09-05', 'Cycling', 6),
    (5, 3, '2026-09-02', 'Cardio', 7),
    (6, 3, '2026-09-06', 'Swimming', 8),
    (7, 4, '2026-09-01', 'Strength', 6),
    (8, 5, '2026-09-01', 'Running', 9),
    (9, 5, '2026-09-02', 'Cycling', 8);

-- Index the keys used for lookups. No speed claim is made for this small demo.
CREATE INDEX idx_activities_user_id ON activities(user_id);
CREATE INDEX idx_workouts_user_id ON workouts(user_id);

-- 1. Calculate overall age and group percentages with all six users as denominator.
SELECT (SELECT COUNT(*) FROM users) AS total_users,
       (SELECT AVG(age) FROM users) AS average_age,
       gender, COUNT(*) AS gender_count,
       ROUND(100.0 * COUNT(*) / (SELECT COUNT(*) FROM users), 1) AS gender_percentage
FROM users
GROUP BY gender
ORDER BY gender_count DESC;

-- 2. Start with users, so a missing activity log does not drop a person.
-- COUNT(a.id), unlike COUNT(*), returns zero for an unmatched user.
SELECT u.id AS user_id, u.name,
       COUNT(a.id) AS total_activities,
       COALESCE(SUM(a.calories_burned), 0) AS total_calories_burned
FROM users AS u
LEFT JOIN activities AS a ON a.user_id = u.id
GROUP BY u.id, u.name
ORDER BY total_calories_burned DESC, u.id;

-- 3. Count log entries by type, not distinct people.
SELECT activity_type, COUNT(*) AS times_performed
FROM activities
GROUP BY activity_type
ORDER BY times_performed DESC, activity_type;

-- 4. Aggregate workouts separately to avoid multiplying activity rows.
-- The original table displays 0 where there are no workouts. This is a display
-- convention, not a measured intensity. For analysis, keep the missing mean NULL.
SELECT u.id AS user_id, u.name,
       COUNT(w.id) AS total_workouts,
       COALESCE(AVG(w.intensity), 0) AS average_intensity
FROM users AS u
LEFT JOIN workouts AS w ON w.user_id = u.id
GROUP BY u.id, u.name
ORDER BY total_workouts DESC, u.name;

-- 5. Rank individual totals, rather than individual activities.
SELECT name, total_calories_burned
FROM (
    SELECT u.id, u.name, SUM(a.calories_burned) AS total_calories_burned
    FROM users AS u
    JOIN activities AS a ON a.user_id = u.id
    GROUP BY u.id, u.name
) AS totals
ORDER BY total_calories_burned DESC, id
LIMIT 3;

-- 6. Confirm both lookup indexes exist.
SELECT name AS index_name, tbl_name AS table_name
FROM sqlite_master
WHERE type = 'index'
  AND name IN ('idx_activities_user_id', 'idx_workouts_user_id')
ORDER BY name;
