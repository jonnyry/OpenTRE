from mock import patch

from models.template_definition import TemplateDefinition, TemplateInput

VALID_TEMPLATE_YAML = """
inputs:
  - name: display_name
  - name: address_space
    default: 10.1.0.0/24
actions:
  - name: install
    script: install.sh
  - name: uninstall
    script: uninstall.sh
outputs:
  - name: connection_uri
    applyTo: [install, upgrade]
  - name: internal_only
    applyTo: [install]
"""


def test_parse_returns_populated_template_definition():
    template = TemplateDefinition.parse(VALID_TEMPLATE_YAML)

    assert template is not None
    assert template.inputs == [
        TemplateInput(name="display_name"),
        TemplateInput(name="address_space", default="10.1.0.0/24"),
    ]
    assert template.actions == {"install": "install.sh", "uninstall": "uninstall.sh"}
    assert template.outputs == {"connection_uri": ["install", "upgrade"], "internal_only": ["install"]}


def test_parse_returns_none_and_logs_on_invalid_yaml():
    with patch("models.template_definition.logger") as mock_logger:
        template = TemplateDefinition.parse("actions: [unterminated")

    assert template is None
    mock_logger.error.assert_called_once()


def test_parse_defaults_missing_sections_to_empty():
    template = TemplateDefinition.parse("{}")

    assert template is not None
    assert template.inputs == []
    assert template.actions == {}
    assert template.outputs == {}
    assert template.raw == {}


def test_outputs_for_action_filters_by_apply_to():
    template = TemplateDefinition.parse(VALID_TEMPLATE_YAML)

    assert template is not None
    assert template.outputs_for_action("install") == ["connection_uri", "internal_only"]
    assert template.outputs_for_action("upgrade") == ["connection_uri"]
    assert template.outputs_for_action("uninstall") == []
