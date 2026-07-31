import json

from models.resource_request_message import ResourceRequestMessage


def test_from_json_populates_fields_from_body():
    raw = json.dumps({
        "id": "resource-id",
        "operationId": "operation-id",
        "stepId": "step-id",
        "action": "install",
        "name": "opentre-workspace-base",
        "version": "1.0.0",
        "parameters": {"display_name": "my workspace"},
    })

    message = ResourceRequestMessage.from_json(raw)

    assert message.id == "resource-id"
    assert message.operationId == "operation-id"
    assert message.stepId == "step-id"
    assert message.action == "install"
    assert message.name == "opentre-workspace-base"
    assert message.version == "1.0.0"
    assert message.body == json.loads(raw)
    assert message.raw == raw


def test_from_json_defaults_missing_fields_to_empty_string():
    raw = json.dumps({"parameters": {}})

    message = ResourceRequestMessage.from_json(raw)

    assert message.id == ""
    assert message.operationId == ""
    assert message.stepId == ""
    assert message.action == ""
    assert message.name == ""
    assert message.version == ""
    assert message.body == {"parameters": {}}
