-- How many copies have come in, and the last one to do so. Counting them for each new device would read the whole table.
-- The Worker keeps it instead of a trigger, because remote D1 can fail to read a migration that has one.
CREATE TABLE room (taken INTEGER NOT NULL, newest TEXT);
INSERT INTO room (taken) SELECT COUNT(*) FROM devices;
