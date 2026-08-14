import logging
from unittest.mock import patch

from libraries.logging import (
    LOGGERS_FOR_ERRORS_ONLY,
    UNWANTED_LOGGERS,
    chunk_log_output,
    configure_loggers,
    initialize_logging,
    shell_output_logger,
)


def test_configure_loggers_silences_noisy_third_party_loggers():
    configure_loggers()

    for logger_name in LOGGERS_FOR_ERRORS_ONLY:
        assert logging.getLogger(logger_name).level == logging.ERROR

    for logger_name in UNWANTED_LOGGERS:
        assert logging.getLogger(logger_name).level == logging.CRITICAL


@patch("libraries.logging.logging.basicConfig")
@patch("libraries.logging.LoggingInstrumentor")
@patch("libraries.logging.configure_azure_monitor")
@patch("libraries.logging.get_log_config")
def test_initialize_logging_skips_azure_monitor_when_no_connection_string(
    mock_get_log_config, mock_configure_azure_monitor, mock_instrumentor, mock_basic_config
):
    mock_get_log_config.return_value = type(
        "LogConfig", (), {"logging_level": "INFO", "application_insights_connection_string": None}
    )()

    initialize_logging()

    mock_configure_azure_monitor.assert_not_called()
    mock_instrumentor.return_value.instrument.assert_called_once()


@patch("libraries.logging.logging.basicConfig")
@patch("libraries.logging.LoggingInstrumentor")
@patch("libraries.logging.configure_azure_monitor")
@patch("libraries.logging.get_log_config")
def test_initialize_logging_configures_azure_monitor_when_connection_string_present(
    mock_get_log_config, mock_configure_azure_monitor, mock_instrumentor, mock_basic_config
):
    mock_get_log_config.return_value = type(
        "LogConfig", (), {"logging_level": "DEBUG", "application_insights_connection_string": "InstrumentationKey=abc"}
    )()

    initialize_logging()

    mock_configure_azure_monitor.assert_called_once()


@patch("libraries.logging.logging.basicConfig")
@patch("libraries.logging.LoggingInstrumentor")
@patch("libraries.logging.configure_azure_monitor")
@patch("libraries.logging.get_log_config")
def test_initialize_logging_maps_unrecognised_level_to_info(
    mock_get_log_config, mock_configure_azure_monitor, mock_instrumentor, mock_basic_config
):
    mock_get_log_config.return_value = type(
        "LogConfig", (), {"logging_level": "NOT_A_REAL_LEVEL", "application_insights_connection_string": None}
    )()

    initialize_logging()

    _, kwargs = mock_instrumentor.return_value.instrument.call_args
    assert kwargs["log_level"] == logging.INFO


@patch("libraries.logging.logger")
def test_shell_output_logger_empty_console_output(mock_logger):
    shell_output_logger("", "prefix", logging.DEBUG)
    mock_logger.debug.assert_called_once_with("shell console output is empty.")


@patch("libraries.logging.logger")
def test_shell_output_logger_image_not_present_locally(mock_logger):
    console_output = "Unable to find image 'test_image' locally\nexecution completed successfully!"
    shell_output_logger(console_output, "prefix", logging.DEBUG)
    mock_logger.debug.assert_called_with("Image not present locally, removing text from console output.")
    mock_logger.log.assert_called_with(logging.INFO, "prefix execution completed successfully!")


@patch("libraries.logging.logger")
def test_shell_output_logger_execution_completed_successfully(mock_logger):
    console_output = "execution completed successfully!"
    shell_output_logger(console_output, "prefix", logging.DEBUG)
    mock_logger.log.assert_called_with(logging.INFO, "prefix execution completed successfully!")


@patch("libraries.logging.logger")
def test_shell_output_logger_normal_case(mock_logger):
    console_output = "Some logs"
    shell_output_logger(console_output, "prefix", logging.DEBUG)
    mock_logger.log.assert_called_with(logging.DEBUG, "prefix Some logs")


@patch("libraries.logging.logger")
def test_shell_output_logger_chunked_logging(mock_logger):
    console_output = "A" * 60000  # 60,000 characters long
    shell_output_logger(console_output, "prefix", logging.DEBUG)
    assert mock_logger.log.call_count == 2
    mock_logger.log.assert_any_call(logging.DEBUG, f"prefix [Log chunk 1 of 2] {'A' * 30000}")
    mock_logger.log.assert_any_call(logging.DEBUG, f"prefix [Log chunk 2 of 2] {'A' * 30000}")


def test_chunk_log_output():
    output = "A" * 60000  # 60,000 characters long
    chunks = list(chunk_log_output(output, chunk_size=30000))
    assert len(chunks) == 2
    assert chunks[0] == "[Log chunk 1 of 2] " + "A" * 30000
    assert chunks[1] == "[Log chunk 2 of 2] " + "A" * 30000


def test_chunk_log_output_single_chunk_has_no_prefix():
    chunks = list(chunk_log_output("short output", chunk_size=30000))
    assert chunks == ["short output"]
