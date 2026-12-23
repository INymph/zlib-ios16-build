package zlibmobile

import (
	"encoding/json"
	"fmt"
	"io"
	"net/http"
	"path/filepath"
	"strings"
	"testing"
	"time"
)

func TestEmbeddedServerFirstRun(t *testing.T) {
	dir := t.TempDir()
	address, err := Start(filepath.Join(dir, "data"), filepath.Join(dir, "downloads"), 0)
	if err != nil {
		t.Fatalf("Start: %v", err)
	}
	t.Cleanup(Stop)

	client := &http.Client{Timeout: 5 * time.Second}
	resp, err := client.Get(address + "healthz")
	if err != nil {
		t.Fatalf("healthz: %v", err)
	}
	body, _ := io.ReadAll(resp.Body)
	resp.Body.Close()
	if resp.StatusCode != http.StatusOK || !strings.Contains(string(body), `"ok":true`) {
		t.Fatalf("healthz = %d %q", resp.StatusCode, body)
	}
	if got := resp.Header.Get("Content-Security-Policy"); !strings.Contains(got, "default-src 'self'") {
		t.Fatalf("missing app security headers: %q", got)
	}

	setupToken := SetupToken()
	if len(setupToken) < 20 {
		t.Fatalf("setup token was not captured: %q", setupToken)
	}
	resp, err = client.Get(address + "api/v1/session")
	if err != nil {
		t.Fatalf("session status: %v", err)
	}
	var status struct {
		Setup         bool `json:"setup"`
		Authenticated bool `json:"authenticated"`
	}
	if err := json.NewDecoder(resp.Body).Decode(&status); err != nil {
		t.Fatalf("decode session status: %v", err)
	}
	resp.Body.Close()
	if !status.Setup || status.Authenticated {
		t.Fatalf("first-run session status = %+v", status)
	}

	// The same payload the React setup form sends from the iOS web view.
	payload := fmt.Sprintf(`{"Token":%q,"Password":"correct horse battery staple"}`, setupToken)
	req, err := http.NewRequest(http.MethodPost, address+"api/v1/session", strings.NewReader(payload))
	if err != nil {
		t.Fatalf("new login request: %v", err)
	}
	req.Header.Set("Content-Type", "application/json")
	req.Header.Set("X-Zlib-Web", "1")
	req.Header.Set("Origin", strings.TrimSuffix(address, "/"))
	resp, err = client.Do(req)
	if err != nil {
		t.Fatalf("setup login: %v", err)
	}
	body, _ = io.ReadAll(resp.Body)
	resp.Body.Close()
	if resp.StatusCode != http.StatusOK || strings.TrimSpace(string(body)) != "true" {
		t.Fatalf("setup login = %d %q", resp.StatusCode, body)
	}
	if len(resp.Cookies()) == 0 || resp.Cookies()[0].Name != "zlib_web" || !resp.Cookies()[0].HttpOnly {
		t.Fatalf("setup login did not issue an HttpOnly session cookie: %+v", resp.Cookies())
	}
}
