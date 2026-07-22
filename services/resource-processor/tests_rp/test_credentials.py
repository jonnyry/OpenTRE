from unittest.mock import AsyncMock, patch

import pytest
from libraries import credentials

pytestmark = pytest.mark.asyncio


@patch("libraries.credentials.DefaultAzureCredential")
async def test_get_postgres_token_async_creates_credential_once_and_reuses_it(mock_credential_cls):
    mock_credential = mock_credential_cls.return_value
    mock_credential.get_token = AsyncMock(side_effect=[
        type("Token", (), {"token": "token-1"})(),
        type("Token", (), {"token": "token-2"})(),
    ])

    first = await credentials.get_postgres_token_async("msi-id")
    second = await credentials.get_postgres_token_async("msi-id")

    assert first == "token-1"
    assert second == "token-2"
    mock_credential_cls.assert_called_once_with(managed_identity_client_id="msi-id")
    assert mock_credential.get_token.call_count == 2
    mock_credential.get_token.assert_called_with(credentials.POSTGRES_TOKEN_SCOPE)


@patch("libraries.credentials.DefaultAzureCredential")
async def test_reset_postgres_credential_closes_and_clears_it(mock_credential_cls):
    mock_credential = mock_credential_cls.return_value
    mock_credential.get_token = AsyncMock(return_value=type("Token", (), {"token": "token-1"})())
    mock_credential.close = AsyncMock()

    await credentials.get_postgres_token_async("msi-id")
    await credentials.reset_postgres_credential()

    mock_credential.close.assert_awaited_once()
    assert credentials._postgres_credential is None

    # a subsequent call must build a fresh credential rather than reuse the closed one
    await credentials.get_postgres_token_async("msi-id")
    assert mock_credential_cls.call_count == 2


async def test_reset_postgres_credential_is_a_no_op_when_nothing_was_ever_created():
    assert credentials._postgres_credential is None

    await credentials.reset_postgres_credential()

    assert credentials._postgres_credential is None
