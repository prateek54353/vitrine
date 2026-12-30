#pragma once
#include <string.h>

// SQL shared by the serial store and the portable persistence test.
#define SGCreateCoverSchema "BEGIN; CREATE TABLE IF NOT EXISTS animated_covers(" \
 "album_id TEXT PRIMARY KEY NOT NULL,asset_id TEXT UNIQUE NOT NULL,format TEXT NOT NULL," \
 "duration REAL,aspect REAL,enabled INTEGER DEFAULT 1,title TEXT,artist TEXT); PRAGMA user_version=1; COMMIT;"
#define SGSaveCoverSQL "INSERT OR REPLACE INTO animated_covers(album_id,asset_id,format,duration,aspect,title,artist) VALUES(?,?,?,?,?,?,?)"
#define SGDeleteCoverSQL "DELETE FROM animated_covers WHERE album_id=? AND asset_id=?"
#define SGToggleCoverSQL "UPDATE animated_covers SET enabled=1-enabled WHERE album_id=? AND asset_id=?"

static inline int SGValidCoverAlbum(const char *uri) {
    return uri && !strncmp(uri,"spotify:album:",14) && strlen(uri)==36 &&
        strspn(uri+14,"abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789")==22;
}
