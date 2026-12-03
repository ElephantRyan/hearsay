-- A rating may now be "not for me": no score, no recommendation, a note if the
-- writer wants one. It takes the book or series out of the writer's Rate tab
-- and their view of others' recommendations; the mark itself is never shown to
-- anyone else (a shared note still is). SQLite can't change a CHECK, so rating and series_rating are rebuilt
-- with every row kept, and the views over them made again with not_for_me
-- (always 0 for what linked servers sent, which is only ever recommended).
DROP VIEW rating_row;
DROP VIEW shared_rating;
DROP VIEW linked_rating_row;
DROP VIEW series_rating_row;
DROP VIEW shared_series;
DROP VIEW linked_series_rating_row;

CREATE TABLE rating_new (
    user_id TEXT NOT NULL,
    item_id TEXT NOT NULL,
    score INTEGER CHECK ((score IS NOT NULL AND score BETWEEN 1 AND 10) OR (score IS NULL AND (recommended = 1 OR note <> '' OR not_for_me = 1))),
    note TEXT NOT NULL,
    recommended INTEGER NOT NULL,
    created_at INTEGER NOT NULL,
    updated_at INTEGER NOT NULL,
    note_shared INTEGER NOT NULL DEFAULT 0,
    not_for_me INTEGER NOT NULL DEFAULT 0 CHECK (not_for_me = 0 OR (score IS NULL AND recommended = 0)),
    PRIMARY KEY (user_id, item_id)
);
INSERT INTO rating_new (user_id, item_id, score, note, recommended, created_at, updated_at, note_shared)
SELECT user_id, item_id, score, note, recommended, created_at, updated_at, note_shared FROM rating;
DROP TABLE rating;
ALTER TABLE rating_new RENAME TO rating;
CREATE INDEX rating_by_item ON rating (item_id);

CREATE TABLE series_rating_new (
    user_id TEXT NOT NULL,
    series_id TEXT NOT NULL,
    score INTEGER CHECK ((score IS NOT NULL AND score BETWEEN 1 AND 10) OR (score IS NULL AND (recommended = 1 OR note <> '' OR not_for_me = 1))),
    note TEXT NOT NULL,
    note_shared INTEGER NOT NULL DEFAULT 0,
    recommended INTEGER NOT NULL,
    created_at INTEGER NOT NULL,
    updated_at INTEGER NOT NULL,
    not_for_me INTEGER NOT NULL DEFAULT 0 CHECK (not_for_me = 0 OR (score IS NULL AND recommended = 0)),
    PRIMARY KEY (user_id, series_id)
);
INSERT INTO series_rating_new (user_id, series_id, score, note, note_shared, recommended, created_at, updated_at)
SELECT user_id, series_id, score, note, note_shared, recommended, created_at, updated_at FROM series_rating;
DROP TABLE series_rating;
ALTER TABLE series_rating_new RENAME TO series_rating;

CREATE VIEW rating_row AS
SELECT r.user_id, u.display_name AS username, r.item_id, b.library_id, b.title, b.authors,
       r.score, r.note, r.recommended, r.created_at, r.updated_at,
       NULL AS via, NULL AS matched_by, r.note_shared, r.not_for_me
FROM rating r
JOIN app_user u ON u.user_id = r.user_id
JOIN book b ON b.item_id = r.item_id;

CREATE VIEW shared_rating AS
SELECT r.user_id, u.display_name AS username, b.title, b.authors,
       COALESCE(b.asin, li.asin) AS asin, COALESCE(b.isbn, li.isbn) AS isbn,
       r.score, CASE WHEN r.note_shared = 1 THEN r.note ELSE '' END AS note, r.updated_at
FROM rating r
JOIN app_user u ON u.user_id = r.user_id
JOIN book b ON b.item_id = r.item_id
LEFT JOIN library_index li ON li.item_id = r.item_id
WHERE r.recommended = 1;

CREATE VIEW linked_rating_row AS
SELECT 'linked-' || lr.link_id || '-' || lr.person_id AS user_id, lr.username,
       lr.item_id, lr.library_id, lr.title, lr.authors, lr.score, lr.note,
       1 AS recommended, lr.updated_at AS created_at, lr.updated_at,
       ls.name AS via, lr.matched_by, 1 AS note_shared, 0 AS not_for_me
FROM linked_rating lr
JOIN linked_server ls ON ls.id = lr.link_id
WHERE lr.item_id IS NOT NULL;

CREATE VIEW series_rating_row AS
SELECT sr.user_id, u.display_name AS username, sr.series_id, s.library_id, s.name, s.authors,
       (SELECT COUNT(*) FROM series_book sb WHERE sb.series_id = sr.series_id) AS books,
       (SELECT sb.item_id FROM series_book sb WHERE sb.series_id = sr.series_id ORDER BY sb.position LIMIT 1) AS first_item_id,
       sr.score, sr.note, sr.recommended, sr.created_at, sr.updated_at, sr.note_shared,
       NULL AS via, sr.not_for_me
FROM series_rating sr
JOIN app_user u ON u.user_id = sr.user_id
JOIN series s ON s.series_id = sr.series_id;

CREATE VIEW shared_series AS
SELECT sr.user_id, u.display_name AS username, s.name AS series_name, s.authors,
       COALESCE(b.title, '') AS first_title,
       COALESCE(b.asin, li.asin) AS asin, COALESCE(b.isbn, li.isbn) AS isbn,
       sr.score, CASE WHEN sr.note_shared = 1 THEN sr.note ELSE '' END AS note, sr.updated_at
FROM series_rating sr
JOIN app_user u ON u.user_id = sr.user_id
JOIN series s ON s.series_id = sr.series_id
LEFT JOIN series_book sb ON sb.series_id = sr.series_id AND sb.position = 0
LEFT JOIN book b ON b.item_id = sb.item_id
LEFT JOIN library_index li ON li.item_id = sb.item_id
WHERE sr.recommended = 1;

CREATE VIEW linked_series_rating_row AS
SELECT 'linked-' || lsr.link_id || '-' || lsr.person_id AS user_id, lsr.username, lsr.series_id,
       s.library_id, s.name, s.authors,
       (SELECT COUNT(*) FROM series_book sb WHERE sb.series_id = lsr.series_id) AS books,
       (SELECT sb.item_id FROM series_book sb WHERE sb.series_id = lsr.series_id ORDER BY sb.position LIMIT 1) AS first_item_id,
       lsr.score, lsr.note, 1 AS recommended, lsr.updated_at AS created_at, lsr.updated_at,
       1 AS note_shared, ls.name AS via, 0 AS not_for_me
FROM linked_series_rating lsr
JOIN linked_server ls ON ls.id = lsr.link_id
JOIN series s ON s.series_id = lsr.series_id
WHERE lsr.series_id IS NOT NULL;
