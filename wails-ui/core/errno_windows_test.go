//go:build windows

package core

import "syscall"

func errNoSpace() error { return syscall.Errno(112) }
