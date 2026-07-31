import asyncio
from contextlib import asynccontextmanager
from core.config import MANAGED_IDENTITY_CLIENT_ID, AAD_AUTHORITY_URL
from azure.core.credentials import TokenCredential
from urllib.parse import urlparse

from azure.identity import (
    DefaultAzureCredential,
    ManagedIdentityCredential,
    ChainedTokenCredential,
)
from azure.identity.aio import (
    DefaultAzureCredential as DefaultAzureCredentialASync,
    ManagedIdentityCredential as ManagedIdentityCredentialASync,
    ChainedTokenCredential as ChainedTokenCredentialASync,
)


def get_credential() -> TokenCredential:
    if MANAGED_IDENTITY_CLIENT_ID:
        return ChainedTokenCredential(
            ManagedIdentityCredential(client_id=MANAGED_IDENTITY_CLIENT_ID)
        )
    else:
        return DefaultAzureCredential(authority=urlparse(AAD_AUTHORITY_URL).netloc,
                                      exclude_shared_token_cache_credential=True,
                                      exclude_workload_identity_credential=True,
                                      exclude_developer_cli_credential=True,
                                      exclude_managed_identity_credential=True,
                                      exclude_powershell_credential=True
                                      )


async def get_credential_async():
    return (
        ChainedTokenCredentialASync(
            ManagedIdentityCredentialASync(client_id=MANAGED_IDENTITY_CLIENT_ID)
        )
        if MANAGED_IDENTITY_CLIENT_ID
        else DefaultAzureCredentialASync(authority=urlparse(AAD_AUTHORITY_URL).netloc,
                                         exclude_shared_token_cache_credential=True,
                                         exclude_workload_identity_credential=True,
                                         exclude_developer_cli_credential=True,
                                         exclude_managed_identity_credential=True,
                                         exclude_powershell_credential=True
                                         )
    )


@asynccontextmanager
async def get_credential_async_context() -> TokenCredential:
    """
    Context manager which yields the default credentials.
    """
    credential = await get_credential_async()
    try:
        yield credential
    finally:
        await credential.close()


POSTGRES_TOKEN_SCOPE = "https://ossrdbms-aad.database.windows.net/.default"

_postgres_credential: TokenCredential = None
_postgres_credential_lock = asyncio.Lock()


async def get_postgres_token_async() -> str:
    """
    Returns an Entra access token for Postgres, to be used as the connection password.

    The credential instance is created once and reused, relying on azure-identity's own
    internal token caching/refresh (it only hits the network again once the cached token is
    close to expiry) rather than re-authenticating on every call.
    """
    global _postgres_credential

    if _postgres_credential is None:
        async with _postgres_credential_lock:
            if _postgres_credential is None:
                _postgres_credential = await get_credential_async()

    token = await _postgres_credential.get_token(POSTGRES_TOKEN_SCOPE)
    return token.token
