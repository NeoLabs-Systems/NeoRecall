"""Loading stale local limits must not prevent an already paired Desk from booting."""

import json

import pytest

from neorecall_desk.config import ConfigStore, ServerLimits, normalize_limits


@pytest.mark.parametrize(
    "cached",
    [
        "not-an-object",
        [1],
        {"chunk_overlap_ms": None},
        {"chunk_target_ms": "n/a"},
        {"chunk_target_ms": 0},
        {"chunk_overlap_ms": -200},
        {"chunk_overlap_ms": 30000},
    ],
)
def test_bad_cache_keeps_pairing_and_safe_recording_defaults(state_dir, cached):
    path = state_dir / "config.json"
    path.write_text(
        json.dumps(
            {
                "client_uuid": "existing-device",
                "device_id": "server-device",
                "backend_url": "https://example.invalid",
                "api_key": "test-key",
                "limits": cached,
            }
        )
    )
    conf = ConfigStore(path).get()
    assert conf.configured
    assert conf.client_uuid == "existing-device"
    assert conf.device_id == "server-device"
    assert conf.limits == ServerLimits()


def test_valid_cached_limits_accept_zero_overlap_and_old_numeric_strings(state_dir):
    path = state_dir / "config.json"
    path.write_text(
        json.dumps(
            {
                "client_uuid": "existing-device",
                "limits": {
                    "chunk_target_ms": "24000",
                    "chunk_overlap_ms": 0,
                    "max_upload_bytes": 10000,
                },
            }
        )
    )
    assert ConfigStore(path).get().limits == ServerLimits(
        chunk_target_ms=24000,
        chunk_overlap_ms=0,
        max_upload_bytes=10000,
    )


def test_meta_limits_share_validation_rules():
    assert normalize_limits(
        {
            "chunkTargetMs": 20000,
            "chunkOverlapMs": 0,
            "chunkMinMs": True,
            "chunkMaxMs": 12.5,
            "maxUploadBytes": 8192,
        },
        camel_case=True,
    ) == ServerLimits(
        chunk_target_ms=20000,
        chunk_overlap_ms=0,
        max_upload_bytes=8192,
    )
    assert (
        normalize_limits(
            {"chunkTargetMs": 10000, "chunkOverlapMs": 10000},
            camel_case=True,
        )
        == ServerLimits()
    )
