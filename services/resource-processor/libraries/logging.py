import logging
import re
from opentelemetry.instrumentation.logging import LoggingInstrumentor
from opentelemetry import trace
from azure.monitor.opentelemetry import configure_azure_monitor
from libraries.config import get_logging_config

UNWANTED_LOGGERS = [
    "azure.core.pipeline.policies.http_logging_policy",
    "azure.eventhub._eventprocessor.event_processor",
    "azure.servicebus._pyamqp.aio._session_async",
    "azure.identity.aio._credentials.managed_identity",
    "azure.identity.aio._credentials.environment",
    "azure.identity.aio._internal.get_token_mixin",
    "azure.identity.aio._internal.decorators",
    "azure.identity.aio._credentials.chained",
    "azure.identity",
    "msal.token_cache"
]

LOGGERS_FOR_ERRORS_ONLY = [
    "uamqp",
    "uamqp.authentication.cbs_auth_async",
    "uamqp.async_ops.client_async",
    "uamqp.async_ops.connection_async",
    "uamqp.async_ops",
    "uamqp.authentication",
    "uamqp.c_uamqp",
    "uamqp.connection",
    "uamqp.receiver",
    "uamqp.async_ops.session_async",
    "uamqp.sender",
    "uamqp.client",
    "azure.servicebus.aio._base_handler_async",
    "azure.monitor.opentelemetry.exporter.export._base",
    "azure.servicebus.aio._base_handler_async",
    "azure.servicebus._pyamqp.aio._connection_async",
    "azure.servicebus._pyamqp.aio._link_async",
    "opentelemetry.attributes",
    "azure.servicebus._pyamqp.aio._management_link_async",
    "azure.servicebus._pyamqp.aio._cbs_async",
    "azure.servicebus._pyamqp.aio._client_async",
    "urllib3.connectionpool"
]

LOGGER_NAME="opentre_resource_processor"

logger = logging.getLogger(LOGGER_NAME)
tracer = trace.get_tracer(LOGGER_NAME)


def configure_loggers():
    for logger_name in LOGGERS_FOR_ERRORS_ONLY:
        logging.getLogger(logger_name).setLevel(logging.ERROR)

    for logger_name in UNWANTED_LOGGERS:
        logging.getLogger(logger_name).setLevel(logging.CRITICAL)


def initialize_logging() -> logging.Logger:

    configure_loggers()

    config = get_logging_config()

    logging_level = logging.INFO

    if config.logging_level == "DEBUG":
        logging_level = logging.DEBUG
    elif config.logging_level == "INFO":
        logging_level = logging.INFO
    elif config.logging_level == "WARNING":
        logging_level = logging.WARNING
    elif config.logging_level == "ERROR":
        logging_level = logging.ERROR

    if config.application_insights_connection_string:
        configure_azure_monitor(
            logger_name=LOGGER_NAME,
            instrumentation_options={
                "azure_sdk": {"enabled": False},
                "flask": {"enabled": False},
                "django": {"enabled": False},
                "fastapi": {"enabled": True},
                "psycopg2": {"enabled": False},
            }
        )

    LoggingInstrumentor().instrument(
        set_logging_format=True,
        logging_format="%(asctime)s %(levelname)s [%(name)s] [%(filename)s:%(lineno)d] - %(message)s",
        inject_trace_context=True,
        log_level=logging_level,
        tracer_provider=tracer._real_tracer  # type: ignore[attr-defined]
    )

    return logger


def chunk_log_output(output: str, chunk_size: int = 30000):
    """
    Split the log output into smaller chunks and prefix each chunk with [Log chunk X of Y].
    """
    total_chunks = (len(output) + chunk_size - 1) // chunk_size
    if total_chunks == 1:
        yield output
        return
    for i in range(0, len(output), chunk_size):
        current_chunk = i // chunk_size + 1
        prefix = f"[Log chunk {current_chunk} of {total_chunks}] "
        yield prefix + output[i:i + chunk_size]


def shell_output_logger(console_output: str, prefix_item: str, logging_level: int):
    if not console_output:
        logger.debug("shell console output is empty.")
        return

    if (logging_level != logging.INFO
            and console_output.startswith("Unable to find image '")
            and "' locally" in console_output):
        console_output = console_output.strip()
        console_output = re.sub(r"Unable to find image '.*' locally", '', console_output)
        if console_output.startswith("\n"):
            console_output = console_output[1:]
        logger.debug("Image not present locally, removing text from console output.")
        logging_level = logging.INFO

    if (logging_level != logging.INFO
            and len(console_output) < 34
            and "execution completed successfully!" in console_output):
        logging_level = logging.INFO

    console_output = console_output.strip()

    if console_output:
        for chunk in chunk_log_output(console_output):
            logger.log(logging_level, f"{prefix_item} {chunk}")
