//go:build windows

package core

import (
	"errors"
	"syscall"
)

func platformClass(err error) failClass {
	var en syscall.Errno
	if !errors.As(err, &en) {
		return failFile
	}
	switch uintptr(en) {
	case 112, 39: // ERROR_DISK_FULL, ERROR_HANDLE_DISK_FULL
		return failDiskFull
	case 21, 53, 64, 67, 1167, 1231: // not ready, bad netpath, netname deleted, bad netname, device not connected, network unreachable
		return failDestGone
	case 32, 33, 121, 1236: // sharing violation, lock violation, semaphore timeout, connection aborted
		return failTransient
	}
	return failFile
}
