//go:build !windows

package core

// FreeSpace returns -1 (unknown) on non-Windows builds; the app ships Windows-only.
func FreeSpace(dir string) int64 { return -1 }
