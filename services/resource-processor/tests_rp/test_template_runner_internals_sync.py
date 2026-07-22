import json
import os
from unittest.mock import patch

import pytest
from libraries.template_runner import _output_type_label, _read_outputs, _write_inputs


def test_write_inputs_writes_params_as_a_single_json_object(tmp_path):
    params = {"display_name": "my workspace", "enable_backup": True, "address_spaces": ["10.1.0.0/24"]}

    path = _write_inputs(str(tmp_path), "inputs.json", params)

    assert path == os.path.join(str(tmp_path), "inputs.json")
    with open(path) as f:
        assert json.load(f) == params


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
    # this is `tofu output -json`'s native shape - a non-jsonencode()'d list output arrives
    # with a real JSON array as its value, and a [kind, element-type] pair as its type.
    outputs_file = tmp_path / "outputs.json"
    outputs_file.write_text(json.dumps({
        "connection_uri": {"value": "https://ws.example.com", "type": "string"},
        "address_spaces": {"value": ["10.1.0.0/24"], "type": ["list", "string"]},
    }))

    result = _read_outputs(str(outputs_file))

    assert {"name": "connection_uri", "value": "https://ws.example.com", "type": "string"} in result
    assert {"name": "address_spaces", "value": ["10.1.0.0/24"], "type": "list"} in result


@pytest.mark.parametrize("tf_type, expected_label", [
    ("string", "string"),
    ("number", "number"),
    ("bool", "boolean"),
    (["list", "string"], "list"),
    (["set", "string"], "set"),
    (["map", "string"], "map"),
    (["object", {"a": "string"}], "object"),
    (["tuple", ["string", "number"]], "tuple"),
    (None, "string"),
])
def test_output_type_label(tf_type, expected_label):
    assert _output_type_label(tf_type) == expected_label
