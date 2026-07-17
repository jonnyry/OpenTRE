from mock import MagicMock
import pytest

from api.dependencies.database import Database

pytestmark = pytest.mark.asyncio


async def test_get_pool():
    pool = await Database().get_pool()
    assert isinstance(pool, MagicMock)
