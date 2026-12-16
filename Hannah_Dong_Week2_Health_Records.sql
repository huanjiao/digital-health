-- Hannah Dong | DH 5160 | Week 2: Health management system
-- SQLite. Run once in an empty database. All records are classroom examples.
-- Transcribed from the Week 2 report; spacing and headings adapted for SQLite.

-- Part 1: DATABASE SCHEMA DESIGN

-- Stores basic patient information
CREATE TABLE patients (
     id INTEGER PRIMARY KEY,
     name TEXT,
     age INTEGER,
     gender TEXT
);

-- Stores patient visit information
CREATE TABLE visits (
     id INTEGER PRIMARY KEY,
     patient_id INTEGER,
     visit_date TEXT,
     reason TEXT
);

-- Stores medication information
CREATE TABLE medications (
     id INTEGER PRIMARY KEY,
     name TEXT,
     dosage TEXT
);

-- Connects patients with prescribed medications
CREATE TABLE prescriptions (
     id INTEGER PRIMARY KEY,
     patient_id INTEGER,
     medication_id INTEGER,

     start_date TEXT,
     end_date TEXT
);

-- Stores scheduled appointment information
CREATE TABLE appointments (
     id INTEGER PRIMARY KEY,
     patient_id INTEGER,
     appointment_date TEXT,
     doctor TEXT
);

-- Part 2: DATA INSERTION

-- Insert patient records
INSERT INTO patients (name, age, gender)
VALUES ('John Doe', 30, 'Male');

INSERT INTO patients (name, age, gender)
VALUES ('Jane Smith', 25, 'Female');

INSERT INTO patients (name, age, gender)
VALUES ('Emily Davis', 40, 'Female');

INSERT INTO patients (name, age, gender)
VALUES ('Michael Brown', 50, 'Male');

INSERT INTO patients (name, age, gender)
VALUES ('Sarah Wilson', 35, 'Female');

-- Insert clinical visit records
INSERT INTO visits (patient_id, visit_date, reason)
VALUES (1, '2024-01-10', 'Routine check-up');

INSERT INTO visits (patient_id, visit_date, reason)
VALUES (2, '2024-01-15', 'Flu symptoms');

INSERT INTO visits (patient_id, visit_date, reason)
VALUES (3, '2024-01-20', 'Annual physical');

INSERT INTO visits (patient_id, visit_date, reason)
VALUES (4, '2024-01-25', 'Chest pain');

INSERT INTO visits (patient_id, visit_date, reason)
VALUES (5, '2024-01-30', 'Headache');

-- Insert medication records
INSERT INTO medications (name, dosage)
VALUES ('Aspirin', '100mg');

INSERT INTO medications (name, dosage)
VALUES ('Ibuprofen', '200mg');

INSERT INTO medications (name, dosage)
VALUES ('Amoxicillin', '500mg');

INSERT INTO medications (name, dosage)
VALUES ('Metformin', '1000mg');

INSERT INTO medications (name, dosage)
VALUES ('Lisinopril', '10mg');

-- Insert prescription records
INSERT INTO prescriptions (patient_id, medication_id, start_date, end_date)
VALUES (1, 1, '2024-02-01', '2024-02-10');

INSERT INTO prescriptions (patient_id, medication_id, start_date, end_date)
VALUES (2, 2, '2024-02-05', '2024-02-15');

INSERT INTO prescriptions (patient_id, medication_id, start_date, end_date)
VALUES (3, 3, '2024-02-10', '2024-02-20');

INSERT INTO prescriptions (patient_id, medication_id, start_date, end_date)
VALUES (4, 4, '2024-02-15', '2024-02-25');

INSERT INTO prescriptions (patient_id, medication_id, start_date, end_date)
VALUES (5, 5, '2024-02-20', '2024-03-01');

-- Insert appointment records
INSERT INTO appointments (patient_id, appointment_date, doctor)
VALUES (1, '2024-03-01', 'Dr. Smith');

INSERT INTO appointments (patient_id, appointment_date, doctor)
VALUES (2, '2024-03-05', 'Dr. Johnson');

INSERT INTO appointments (patient_id, appointment_date, doctor)
VALUES (3, '2024-03-10', 'Dr. Lee');

INSERT INTO appointments (patient_id, appointment_date, doctor)
VALUES (4, '2024-03-15', 'Dr. Brown');

INSERT INTO appointments (patient_id, appointment_date, doctor)
VALUES (5, '2024-03-20', 'Dr. Williams');

-- Part 3: SQL QUERIES

-- Query 1: Retrieve all patients and sort by age
SELECT *
FROM patients
ORDER BY age ASC;

-- Query 2: Retrieve one specific patient
SELECT *
FROM patients
WHERE name = 'Michael Brown';

-- Query 3: Retrieve all medications
SELECT *
FROM medications;

-- Query 4: Retrieve the dosage for Metformin
SELECT dosage
FROM medications
WHERE name = 'Metformin';

-- Query 5: Retrieve all appointments
SELECT *
FROM appointments;

-- Query 6: Retrieve Dr. Williams's appointment date
SELECT appointment_date
FROM appointments
WHERE doctor = 'Dr. Williams';
