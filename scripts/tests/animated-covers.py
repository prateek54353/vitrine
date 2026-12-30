"""Compile the same identifier validator and run the store's SQL with real SQLite."""
import pathlib
import sqlite3
import subprocess
import tempfile

source = pathlib.Path(__file__).resolve().parents[2] / 'tweak/Sources/Shared/AnimatedCovers'
with tempfile.TemporaryDirectory() as folder:
    binary = pathlib.Path(folder) / 'schema'
    subprocess.run(['cc', '-Wall', '-Werror', '-I', str(source), '-x', 'c', '-', '-o', str(binary)],
                   input=r'''
#include <assert.h>
#include <stdio.h>
#include "SGCoverSchema.h"
int main(void) {
    assert(SGValidCoverAlbum("spotify:album:1234567890AbcDeFGHIJKL"));
    assert(!SGValidCoverAlbum("spotify:local:1234567890AbcDeFGHIJKL"));
    assert(!SGValidCoverAlbum("spotify:track:1234567890AbcDeFGHIJKL"));
    assert(!SGValidCoverAlbum("spotify:album:1234567890AbcDeFGHIJK/"));
    assert(!SGValidCoverAlbum("spotify:album:123"));
    assert(!SGValidCoverAlbum(NULL));
    puts(SGCreateCoverSchema);
    puts(SGSaveCoverSQL);
    puts(SGToggleCoverSQL);
    puts(SGDeleteCoverSQL);
}
''', text=True, check=True)
    create, save, toggle, remove = subprocess.check_output([binary], text=True).splitlines()
    path = pathlib.Path(folder) / 'covers.sqlite'
    db = sqlite3.connect(path)
    db.executescript(create)
    assert db.execute('PRAGMA user_version').fetchone() == (1,)
    album = 'spotify:album:1234567890AbcDeFGHIJKL'
    args = ('GIF', 3.0, 1.0, None, None)
    db.execute(save, (album, 'one', *args))
    db.commit()
    db.close()
    db = sqlite3.connect(path)
    def rows():
        return db.execute('SELECT album_id, asset_id, enabled FROM animated_covers').fetchall()
    assert rows() == [(album, 'one', 1)]
    db.execute(toggle, (album, 'one'))
    assert rows() == [(album, 'one', 0)]
    try:
        db.execute(save, (album, 'bad', None, *args[1:]))
        raise AssertionError('accepted invalid row')
    except sqlite3.IntegrityError:
        assert rows() == [(album, 'one', 0)]
    db.execute(save, (album, 'two', *args))
    db.execute(remove, (album, 'one'))
    assert rows() == [(album, 'two', 1)]
    db.execute(remove, (album, 'two'))
    assert not rows()
    db.close()
print('Animated Covers identifier and SQLite tests passed')
