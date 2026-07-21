import json
import os

import pytest
from mock import patch

from libraries.template_runner import _parse_output_value, _read_outputs, _write_inputs


def test_write_inputs_writes_key_value_lines(tmp_path):
    path = _write_inputs(str(tmp_path), "inputs.env", {"display_name": "my workspace", "enabled": "true"})

    assert path == os.path.join(str(tmp_path), "inputs.env")
    with open(path) as f:
        assert f.read() == "display_name=my workspace\nenabled=true\n"


def test_read_outputs_returns_empty_list_when_file_missing(tmp_path):
    assert _read_outputs(str(tmp_path / "outputs.json")) == []


def test_read_outputs_returns_empty_list_and_logs_on_invalid_json(tmp_path):
    outputs_file = tmp_path / "outputs.json"
    outputs_file.write_text("not valid json")

    with patch("libraries.template_runner.logger") as mock_logger:
        result = _read_outputs(str(outputs_file))

    assert result == []
    mock_logger.error.assert_called_once()


def test_read_outputs_parses_raw_outputs_into_named_list(tmp_path):
    outputs_file = tmp_path / "outputs.json"
    outputs_file.write_text(json.dumps({
        "connection_uri": {"value": "https://ws.example.com", "type": "string"},
        "address_spaces": {"value": "[\"10.1.0.0/24\"]", "type": "list"},
    }))

    result = _read_outputs(str(outputs_file))

    assert {"name": "connection_uri", "value": "https://ws.example.com", "type": "string"} in result
    assert {"name": "address_spaces", "value": ["10.1.0.0/24"], "type": "list"} in result


@pytest.mark.parametrize("value, expected", [
    ('["10.1.0.0/24", "10.1.1.0/24"]', ["10.1.0.0/24", "10.1.1.0/24"]),
    ('{"key": "value"}', {"key": "value"}),
    ("plain string", "plain string"),
    ("not json but has a { brace", "not json but has a { brace"),
    (42, 42),
    (True, True),
    (None, None),
])
def test_parse_output_value(value, expected):
    assert _parse_output_value(value) == expected


def test_parse_output_value_strips_backslashes_before_parsing():
    # terraform/opentofu jsonencode() output arrives with the whole thing further escaped
    assert _parse_output_value('[\\"10.1.0.0/24\\"]') == ["10.1.0.0/24"]
