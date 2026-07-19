import asyncio
from azure.identity.aio import DefaultAzureCredential

POSTGRES_TOKEN_SCOPE = "https://ossrdbms-aad.database.windows.net/.default"

_postgres_credential: DefaultAzureCredential | None = None
_postgres_credential_lock = asyncio.Lock()


async def get_postgres_token_async(vmss_msi_id: str) -> str:
    """
    Returns an Entra access token for Postgres, to be used as the connection password.

    The credential instance is created once per process and reused, relying on azure-identity's
    own internal token caching/refresh (it only hits the network again once the cached token is
    close to expiry) rather than re-authenticating for every new pool connection.
    """
    global _postgres_credential

    if _postgres_credential is None:
        async with _postgres_credential_lock:
            if _postgres_credential is None:
                _postgres_credential = DefaultAzureCredential(managed_identity_client_id=vmss_msi_id)

    token = await _postgres_credential.get_token(POSTGRES_TOKEN_SCOPE)
    return token.token
