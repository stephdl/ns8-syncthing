//
// Copyright (C) 2026 Nethesis S.r.l.
// SPDX-License-Identifier: GPL-3.0-or-later
//

// A stopped Syncthing answers 0 devices: unknown, not "no device"
export function knownDevices(syncStatus) {
  return syncStatus && syncStatus.running ? syncStatus.devices : null;
}

export function hostState(savedHost, syncStatus, isUnlocked) {
  if (!savedHost || knownDevices(syncStatus) === 0) {
    return "free";
  }
  return isUnlocked ? "unlocked" : "locked";
}
