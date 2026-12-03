//go:build !windows

package core

import (
	"errors"
	"syscall"
)

func platformClass(err error) failClass {
	switch {
	case errors.Is(err, syscall.ENOSPC), errors.Is(err, syscall.EDQUOT):
		return failDiskFull
	case errors.Is(err, syscall.ENODEV), errors.Is(err, syscall.ESTALE), errors.Is(err, syscall.ENXIO):
		return failDestGone
	case errors.Is(err, syscall.EIO), errors.Is(err, syscall.EAGAIN), errors.Is(err, syscall.EINTR), errors.Is(err, syscall.ETXTBSY):
		return failTransient
	}
	return failFile
}
