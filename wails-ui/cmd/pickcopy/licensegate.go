package main

// LicenseGate backend wiring (port of the KStudio desktop license gate,
// protocol per docs/LICENSE-SETUP.md @ 95c5773).
//
// DEFAULT OFF: the gate only runs when PICKCOPY_LICENSE=1 is set in the
// environment at startup. With it off the app behaves exactly as before.
// When on: launch checks the saved key online with two independent checks
// against GET {server}/license/a2a32/{key}/verify?scope=PickCopy -
// L1: status answer + RSA check of the server-signed timestamp challenge;
// L2: a fresh random 128-bit challenge whose signedChallenge must verify
// against the pinned public key below (RSA-2048, SHA-256).
// Explicit negatives lock with a specific reason and never get grace.
// Unreachable/unusable server: a key validated within the last 72h unlocks
// in offline mode; past that it locks OFFLINE_EXPIRED.

import (
	"crypto"
	"crypto/rand"
	"crypto/rsa"
	"crypto/sha256"
	"crypto/x509"
	"encoding/base64"
	"encoding/hex"
	"encoding/json"
	"encoding/pem"
	"errors"
	"fmt"
	"net/http"
	"net/url"
	"os"
	"path/filepath"
	"strconv"
	"strings"
	"time"
)

const (
	licenseUserID      = "a2a32"
	licenseScope       = "PickCopy"
	licenseGraceHours  = 72
	licenseDefaultHost = "https://api.licensegate.io"
)

// Public half of the dashboard key pair; safe to ship (same key as the
// KStudio shell's PUBLIC_KEY_PEM).
const licensePublicKeyPEM = `-----BEGIN PUBLIC KEY-----
MIIBIjANBgkqhkiG9w0BAQEFAAOCAQ8AMIIBCgKCAQEAzZAPJxD8VhML7MtkkYe7
5RDapPth1Qq12CGU282zY+Tk7Dv/4EqaZqqphxoswYQqw5j0ibQQNWIGwtz418l7
nNV5UX5fXybWHxKJxUBMF4I8H7VJ4eWv8+RbhtOpwnOrsgMd0OGPv4Bp1FO9wX8r
TeXGSkB6WLLERCPpicjI7QDfRkedMxTPRKTLpuwXVJBtFYXz6eVGvA9PhvTodcHO
cvKL6NzMJGs8HvbYsbcNq6E4edjLDBoPgkgfi6fIDxJxeMo4hid+Yspoqf3Op+HY
Iu9zo8JwCTS6iMP2vJe9ZuTC2jf2oEMTZOCabtK7mSfNdYeU6d1o67gdJ6lhVCgD
nQIDAQAB
-----END PUBLIC KEY-----`

// Online is the outcome of one full online validation.
type Online int

const (
	OnValid Online = iota
	OnNotFound
	OnNotActive
	OnExpired
	OnScopeFailed
	OnIPLimit
	OnRateLimit
	OnChallengeFailed
	OnUnreachable // connection error, bad JSON, "error" field, unusable answer
)

// explicit negatives lock with a specific message and never get grace
func (o Online) explicitNegative() bool {
	switch o {
	case OnNotFound, OnNotActive, OnExpired, OnScopeFailed, OnIPLimit, OnRateLimit, OnChallengeFailed:
		return true
	}
	return false
}

func (o Online) reason() string {
	switch o {
	case OnNotFound:
		return "NOT_FOUND"
	case OnNotActive:
		return "NOT_ACTIVE"
	case OnExpired:
		return "EXPIRED"
	case OnScopeFailed:
		return "SCOPE_FAILED"
	case OnIPLimit:
		return "IP_LIMIT_EXCEEDED"
	case OnRateLimit:
		return "RATE_LIMIT_EXCEEDED"
	case OnChallengeFailed:
		return "CHALLENGE_FAILED"
	}
	return "SERVER_ERROR"
}

type gateState struct {
	Key           string `json:"key,omitempty"`
	Server        string `json:"server,omitempty"`
	LastValidUnix int64  `json:"lastValidUnix,omitempty"`
}

type GateStatus struct {
	Locked     bool   `json:"locked"`
	Reason     string `json:"reason"` // NEED_KEY, VALID, OFFLINE_GRACE, OFFLINE_EXPIRED, or the explicit negative
	Offline    bool   `json:"offline"`
	HasKey     bool   `json:"hasKey"`
	Server     string `json:"server"`
	GraceHours int64  `json:"graceHours"`
}

func gateStatePath() string {
	dir, err := os.UserConfigDir()
	if err != nil {
		dir = os.TempDir()
	}
	return filepath.Join(dir, "PickCopy", "license-gate.json")
}

func loadGateState() gateState {
	var st gateState
	b, err := os.ReadFile(gateStatePath())
	if err == nil {
		_ = json.Unmarshal(b, &st)
	}
	return st
}

func saveGateState(st gateState) error {
	p := gateStatePath()
	if err := os.MkdirAll(filepath.Dir(p), 0o755); err != nil {
		return err
	}
	b, err := json.MarshalIndent(st, "", "  ")
	if err != nil {
		return err
	}
	return os.WriteFile(p, b, 0o600)
}

// decide maps (saved state, online result, now) onto a gate status. Pure.
func decide(st gateState, on Online, now int64) GateStatus {
	base := GateStatus{HasKey: st.Key != "", Server: st.Server, GraceHours: licenseGraceHours}
	if st.Key == "" {
		base.Locked, base.Reason = true, "NEED_KEY"
		return base
	}
	switch {
	case on == OnValid:
		base.Reason = "VALID"
		return base
	case on.explicitNegative():
		base.Locked, base.Reason = true, on.reason()
		return base
	default: // unreachable / unusable
		if st.LastValidUnix > 0 && now >= st.LastValidUnix && now-st.LastValidUnix <= licenseGraceHours*3600 {
			base.Reason, base.Offline = "OFFLINE_GRACE", true
			return base
		}
		base.Locked, base.Reason = true, "OFFLINE_EXPIRED"
		return base
	}
}

func normalizeServerURL(raw string) (string, error) {
	raw = strings.TrimSpace(raw)
	if raw == "" {
		return licenseDefaultHost, nil
	}
	u, err := url.Parse(raw)
	if err != nil || u.Scheme == "" || u.Host == "" {
		return "", errors.New("not a URL")
	}
	if u.Scheme == "https" {
		return strings.TrimSuffix(raw, "/"), nil
	}
	// http allowed only for loopback self-host tests
	host := u.Hostname()
	if u.Scheme == "http" && (host == "localhost" || host == "127.0.0.1" || host == "::1") {
		return strings.TrimSuffix(raw, "/"), nil
	}
	return "", errors.New("server URL must be https (http only for localhost)")
}

var licenseHTTP = &http.Client{Timeout: 8 * time.Second}

// licensePinnedPEM is the key verification uses; tests override it.
var licensePinnedPEM = licensePublicKeyPEM

func licenseRSAPublic() (*rsa.PublicKey, error) {
	block, _ := pem.Decode([]byte(licensePinnedPEM))
	if block == nil {
		return nil, errors.New("pinned public key does not parse")
	}
	k, err := x509.ParsePKIXPublicKey(block.Bytes)
	if err != nil {
		return nil, err
	}
	rsaKey, ok := k.(*rsa.PublicKey)
	if !ok {
		return nil, errors.New("pinned key is not RSA")
	}
	return rsaKey, nil
}

func rsaVerifyChallenge(pub *rsa.PublicKey, challenge []byte, signedB64 string) bool {
	sig, err := base64.StdEncoding.DecodeString(signedB64)
	if err != nil {
		return false
	}
	h := sha256.Sum256(challenge)
	return rsa.VerifyPKCS1v15(pub, crypto.SHA256, h[:], sig) == nil
}

type verifyAnswer struct {
	Valid           bool   `json:"valid"`
	Result          string `json:"result"`
	Error           string `json:"error"`
	SignedChallenge string `json:"signedChallenge"`
}

// fetchVerify performs one GET against the verify endpoint and classifies the
// answer. challenge may be empty (not sent).
func fetchVerify(server, key, challenge string) (Online, string) {
	u := fmt.Sprintf("%s/license/%s/%s/verify?scope=%s",
		strings.TrimSuffix(server, "/"), licenseUserID,
		url.PathEscape(key), url.QueryEscape(licenseScope))
	if challenge != "" {
		u += "&challenge=" + url.QueryEscape(challenge)
	}
	req, err := http.NewRequest(http.MethodGet, u, nil)
	if err != nil {
		return OnUnreachable, ""
	}
	req.Header.Set("User-Agent", "PickCopy/"+appVersion)
	resp, err := licenseHTTP.Do(req)
	if err != nil {
		return OnUnreachable, ""
	}
	defer resp.Body.Close()
	var data verifyAnswer
	if err := json.NewDecoder(resp.Body).Decode(&data); err != nil {
		return OnUnreachable, ""
	}
	if data.Error != "" {
		return OnUnreachable, ""
	}
	on := OnUnreachable
	switch data.Result {
	case "VALID":
		if data.Valid {
			on = OnValid
		}
	case "NOT_FOUND":
		on = OnNotFound
	case "NOT_ACTIVE":
		on = OnNotActive
	case "EXPIRED":
		on = OnExpired
	case "LICENSE_SCOPE_FAILED":
		on = OnScopeFailed
	case "IP_LIMIT_EXCEEDED":
		on = OnIPLimit
	case "RATE_LIMIT_EXCEEDED":
		on = OnRateLimit
	}
	if on == OnUnreachable {
		return OnUnreachable, ""
	}
	if !data.Valid && on == OnValid {
		return OnUnreachable, ""
	}
	return on, data.SignedChallenge
}

// verifyOnline runs L1 (status + timestamp challenge) then L2 (fresh random
// challenge). Both must pass.
func verifyOnline(server, key string) Online {
	pub, err := licenseRSAPublic()
	if err != nil {
		return OnChallengeFailed
	}
	// L1: timestamp challenge, as the vendored module issues it
	ts := strconv.FormatInt(time.Now().UnixMilli(), 10)
	on, signed := fetchVerify(server, key, ts)
	if on != OnValid {
		return on
	}
	if signed == "" || !rsaVerifyChallenge(pub, []byte(ts), signed) {
		return OnChallengeFailed
	}
	// L2: fresh random 128-bit challenge
	rb := make([]byte, 16)
	if _, err := rand.Read(rb); err != nil {
		return OnChallengeFailed
	}
	ch := hex.EncodeToString(rb)
	on, signed = fetchVerify(server, key, ch)
	if on != OnValid {
		return on
	}
	if signed == "" || !rsaVerifyChallenge(pub, []byte(ch), signed) {
		return OnChallengeFailed
	}
	return OnValid
}
