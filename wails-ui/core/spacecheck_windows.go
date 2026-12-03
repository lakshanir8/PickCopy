//go:build windows

package core

import "golang.org/x/sys/windows"

// FreeSpace returns the free bytes available to the current user on the volume
// holding dir, or -1 when it cannot be determined (callers then skip the check).
func FreeSpace(dir string) int64 {
	p, err := windows.UTF16PtrFromString(dir)
	if err != nil {
		return -1
	}
	var free, total, totalFree uint64
	// GetDiskFreeSpaceExW: free = bytes available to the user (quota-aware).
	if err := windows.GetDiskFreeSpaceEx(p, &free, &total, &totalFree); err != nil {
		// dir may not exist yet (dated sub-folder): walk up handled by caller.
		return -1
	}
	return int64(free)
}
