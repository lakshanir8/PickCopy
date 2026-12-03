//go:build !windows

package core

import "os"

// link() fails with EEXIST rather than replacing; fall back to check+rename on filesystems without hard links.
func commitNoReplace(tmp, dst string) error {
	if err := os.Link(tmp, dst); err == nil {
		return os.Remove(tmp)
	} else if os.IsExist(err) {
		return err
	}
	if _, err := os.Lstat(dst); err == nil {
		return os.ErrExist
	}
	return os.Rename(tmp, dst)
}
