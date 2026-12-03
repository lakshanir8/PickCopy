//go:build windows

package core

import "golang.org/x/sys/windows"

// MoveFileEx without MOVEFILE_REPLACE_EXISTING: atomic and refuses to replace; works on NTFS, exFAT and FAT.
func commitNoReplace(tmp, dst string) error {
	a, err := windows.UTF16PtrFromString(tmp)
	if err != nil {
		return err
	}
	b, err := windows.UTF16PtrFromString(dst)
	if err != nil {
		return err
	}
	return windows.MoveFileEx(a, b, 0)
}
