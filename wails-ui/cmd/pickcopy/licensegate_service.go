package main

// Service wiring for the LicenseGate backend (licensegate.go).
// The whole gate is inert unless PICKCOPY_LICENSE=1 is set at startup.

import (
	"os"
	"time"
)

func licenseGateOn() bool { return os.Getenv("PICKCOPY_LICENSE") == "1" }

// licenseCheck performs a full launch check: saved state -> online validation
// -> grace decision. When the gate is off it reports an unlocked, reason OFF
// status without any network traffic.
func (s *PickCopyService) licenseCheck() GateStatus {
	if !licenseGateOn() {
		return GateStatus{Reason: "OFF", GraceHours: licenseGraceHours}
	}
	st := loadGateState()
	if st.Server == "" {
		st.Server = licenseDefaultHost
	}
	if st.Key == "" {
		return decide(st, OnUnreachable, time.Now().Unix())
	}
	server, err := normalizeServerURL(st.Server)
	if err != nil {
		return decide(st, OnUnreachable, time.Now().Unix())
	}
	on := verifyOnline(server, st.Key)
	now := time.Now().Unix()
	if on == OnValid {
		st.LastValidUnix = now
		if err := saveGateState(st); err != nil {
			s.logf("license state not saved: %v", err)
		}
	}
	return decide(st, on, now)
}

// LicenseStatus is the launch check. It runs the online validation
// synchronously; the frontend calls it once at startup when the gate is on.
func (s *PickCopyService) LicenseStatus() GateStatus {
	st := s.licenseCheck()
	if licenseGateOn() {
		s.logf("License check: %s (offline=%v)", st.Reason, st.Offline)
	}
	return st
}

// LicenseActivate verifies a key online and stores it on VALID.
func (s *PickCopyService) LicenseActivate(key string) GateStatus {
	if !licenseGateOn() {
		return GateStatus{Reason: "OFF", GraceHours: licenseGraceHours}
	}
	st := loadGateState()
	if st.Server == "" {
		st.Server = licenseDefaultHost
	}
	server, err := normalizeServerURL(st.Server)
	if err != nil {
		return decide(st, OnUnreachable, time.Now().Unix())
	}
	on := verifyOnline(server, key)
	now := time.Now().Unix()
	if on == OnValid {
		st.Key = key
		st.LastValidUnix = now
		if err := saveGateState(st); err != nil {
			s.logf("license state not saved: %v", err)
		}
	}
	status := decide(gateState{Key: key, Server: st.Server, LastValidUnix: st.LastValidUnix}, on, now)
	if on.explicitNegative() || on == OnUnreachable {
		// never stamp an unverified key into saved state
		status.HasKey = st.Key != ""
	}
	s.logf("License activation attempt: %s", status.Reason)
	return status
}

// LicenseSetServer saves the validation server URL.
func (s *PickCopyService) LicenseSetServer(rawURL string) GateStatus {
	if !licenseGateOn() {
		return GateStatus{Reason: "OFF", GraceHours: licenseGraceHours}
	}
	server, err := normalizeServerURL(rawURL)
	if err != nil {
		st := loadGateState()
		out := decide(st, OnUnreachable, time.Now().Unix())
		out.Reason = "BAD_SERVER_URL"
		return out
	}
	st := loadGateState()
	st.Server = server
	if err := saveGateState(st); err != nil {
		s.logf("license state not saved: %v", err)
	}
	return decide(st, OnUnreachable, time.Now().Unix())
}

// LicenseForget removes the saved key.
func (s *PickCopyService) LicenseForget() GateStatus {
	st := loadGateState()
	st.Key = ""
	st.LastValidUnix = 0
	if err := saveGateState(st); err != nil {
		s.logf("license state not saved: %v", err)
	}
	return decide(st, OnUnreachable, time.Now().Unix())
}
