# SPDX-License-Identifier: GPL-3.0-or-later
USE_DEVICE_DAEMON ?= udev

ifneq ($(filter-out none,$(USE_DEVICE_DAEMON)),)
$(call feature-requires,$(if $(filter device-daemon-%,$(USE_DEVICE_DAEMON)),$(USE_DEVICE_DAEMON),device-daemon-$(USE_DEVICE_DAEMON)))
endif

RD_MNT_SOURCE_dev      ?= udevfs
RD_MNT_TARGET_dev      ?= /dev
RD_MNT_FSTYPE_dev      ?= devtmpfs
RD_MNT_OPTIONS_dev     ?= mode=755,size=5m,x-initrd.fallback=tmpfs
RD_MNT_EXPORT_dev      ?= yes

RD_MNT_SOURCE_run      ?= runfs
RD_MNT_TARGET_run      ?= /run
RD_MNT_FSTYPE_run      ?= tmpfs
RD_MNT_OPTIONS_run     ?= mode=755
RD_MNT_EXPORT_run      ?= yes

RD_MNT_SOURCE_sys      ?= sysfs
RD_MNT_TARGET_sys      ?= /sys
RD_MNT_FSTYPE_sys      ?= sysfs
RD_MNT_OPTIONS_sys     ?= nodev,noexec,nosuid

RD_MNT_SOURCE_efivars  ?= efivarfs
RD_MNT_TARGET_efivars  ?= /sys/firmware/efi/efivars
RD_MNT_FSTYPE_efivars  ?= efivarfs
RD_MNT_OPTIONS_efivars ?= rw,nosuid,nodev,noexec,relatime,nofail,x-initrd.modprobe=fs-efivarfs

RD_MNT_SOURCE_devpts   ?= devpts
RD_MNT_TARGET_devpts   ?= /dev/pts
RD_MNT_FSTYPE_devpts   ?= devpts
RD_MNT_MKDIR_devpts    ?= 0755

RD_MNT_SOURCE_devshm   ?= shmfs
RD_MNT_TARGET_devshm   ?= /dev/shm
RD_MNT_FSTYPE_devshm   ?= tmpfs
RD_MNT_MKDIR_devshm    ?= 1777
