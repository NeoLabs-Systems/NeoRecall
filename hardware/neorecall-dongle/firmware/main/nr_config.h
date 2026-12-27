/* SPDX-License-Identifier: MIT */
#pragma once

#include <stdbool.h>
#include <stdint.h>

#include "core/nr_ctl_proto.h"

#ifdef __cplusplus
extern "C" {
#endif

typedef struct {
    bool has_headset;
    uint8_t headset_mac[6];
    char headset_name[64];
    nr_audio_mode_t mode;
} nr_config_t;

void nr_config_init(void);
void nr_config_get(nr_config_t *out);
void nr_config_set_headset(const uint8_t mac[6], const char *name);
void nr_config_clear_headset(void);
void nr_config_set_mode(nr_audio_mode_t mode);

#ifdef __cplusplus
}
#endif
