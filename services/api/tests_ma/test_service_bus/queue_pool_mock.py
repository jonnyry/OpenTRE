from mock import AsyncMock


class FakeCursor:
    """Minimal async-context-manager stand-in for a psycopg AsyncCursor - just enough to
    assert what SQL a call site ran, without touching a real connection pool."""

    def __init__(self):
        self.execute = AsyncMock()
        self.fetchone = AsyncMock(return_value=None)
        self.fetchall = AsyncMock(return_value=[])

    async def __aenter__(self):
        return self

    async def __aexit__(self, *args):
        return False


class FakeConnection:
    def __init__(self, cursor: FakeCursor):
        self._cursor = cursor

    def cursor(self):
        return self._cursor

    async def __aenter__(self):
        return self

    async def __aexit__(self, *args):
        return False


class FakePool:
    """Minimal stand-in for psycopg_pool.AsyncConnectionPool - just enough for
    `async with pool.connection() as conn: async with conn.cursor() as cur: ...`."""

    def __init__(self, cursor: FakeCursor = None):
        self.cursor = cursor or FakeCursor()
        self._connection = FakeConnection(self.cursor)

    def connection(self):
        return self._connection
