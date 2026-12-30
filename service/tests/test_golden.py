import pytest

from tests.golden import assert_matches_golden, write_golden

PING = {"name": "system_ping", "outputSchema": {"properties": {"pong": {"type": "boolean"}}}}


def test_a_matching_golden_passes(tmp_path):
    path = tmp_path / "system_ping.json"
    write_golden(path, PING)

    assert_matches_golden(path, PING, "just regen")


def test_a_schema_change_fails_with_a_diff_and_a_regenerate_hint(tmp_path):
    path = tmp_path / "system_ping.json"
    write_golden(path, PING)
    changed = {"name": "system_ping", "outputSchema": {"properties": {"pong": {"type": "string"}}}}

    with pytest.raises(AssertionError) as caught:
        assert_matches_golden(path, changed, "just regen")

    message = str(caught.value)
    assert "regenerate with `just regen`" in message
    assert "--- system_ping.json (committed)" in message
    assert "+++ system_ping.json (live)" in message
    assert '-        "type": "boolean"' in message
    assert '+        "type": "string"' in message


def test_a_missing_golden_fails_with_the_regenerate_hint(tmp_path):
    with pytest.raises(AssertionError, match="regenerate with `just regen`"):
        assert_matches_golden(tmp_path / "new_tool.json", PING, "just regen")
