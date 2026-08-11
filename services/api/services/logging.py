import logging
from opentelemetry.instrumentation.logging import LoggingInstrumentor
from opentelemetry import trace
from azure.monitor.opentelemetry import configure_azure_monitor

from core.config import APPLICATIONINSIGHTS_CONNECTION_STRING, LOGGING_LEVEL

UNWANTED_LOGGERS = [
    "azure.core.pipeline.policies.http_logging_policy",
    "azure.eventhub._eventprocessor.event_processor",
    "azure.identity.aio._credentials.managed_identity",
    "azure.identity.aio._credentials.environment",
    "azure.identity.aio._internal.get_token_mixin",
    "azure.identity.aio._internal.decorators",
    "azure.identity.aio._credentials.chained",
    "azure.identity",
    "msal.token_cache",
]

LOGGERS_FOR_ERRORS_ONLY = [
    "azure.monitor.opentelemetry.exporter.export._base",
    "opentelemetry.attributes",
    "uamqp",
    "uamqp.async_ops",
    "uamqp.async_ops.client_async",
    "uamqp.async_ops.connection_async",
    "uamqp.async_ops.session_async",
    "uamqp.authentication",
    "uamqp.authentication.cbs_auth_async",
    "uamqp.c_uamqp",
    "uamqp.client",
    "uamqp.connection",
    "uamqp.receiver",
    "uamqp.sender",
    "urllib3.connectionpool"
]

logger = logging.getLogger("opentre_api")
tracer = trace.get_tracer("opentre_api")


def configure_loggers():
    for logger_name in LOGGERS_FOR_ERRORS_ONLY:
        logging.getLogger(logger_name).setLevel(logging.ERROR)

    for logger_name in UNWANTED_LOGGERS:
        logging.getLogger(logger_name).setLevel(logging.CRITICAL)


def initialize_logging() -> logging.Logger:

    configure_loggers()

    logging_level = logging.INFO

    if LOGGING_LEVEL == "INFO":
        logging_level = logging.INFO
    elif LOGGING_LEVEL == "DEBUG":
        logging_level = logging.DEBUG
    elif LOGGING_LEVEL == "WARNING":
        logging_level = logging.WARNING
    elif LOGGING_LEVEL == "ERROR":
        logging_level = logging.ERROR

    if APPLICATIONINSIGHTS_CONNECTION_STRING:
        configure_azure_monitor(
            logger_name="opentre_api",
            instrumentation_options={
                "azure_sdk": {"enabled": False},
                "flask": {"enabled": False},
                "django": {"enabled": False},
                "fastapi": {"enabled": True},
                "psycopg2": {"enabled": False},
            },
            connection_string=APPLICATIONINSIGHTS_CONNECTION_STRING
        )

    LoggingInstrumentor().instrument(
        set_logging_format=True,
        log_level=logging_level,
        tracer_provider=tracer._real_tracer,
        # configure_azure_monitor() above already attaches an export handler to "opentre_api";
        # without this, LoggingInstrumentor adds a second one to the root logger, so every
        # record gets exported twice (once directly, once via propagation to root).
        enable_log_auto_instrumentation=False,
    )

    logger.info("Logging initialized with level: %s", LOGGING_LEVEL)

    return logger
