// Package zlibmobile embeds the zlib web application in a mobile process.
// It is built with gomobile bind; the exported API is intentionally small.
package zlibmobile

import (
	"context"
	"errors"
	"fmt"
	"net"
	"net/http"
	"os"
	"path/filepath"
	"strconv"
	"strings"
	"sync"
	"time"

	"github.com/heartleo/zlib/internal/cli"
	"github.com/heartleo/zlib/internal/server"
)

const tokenPrefix = "One-time setup token:"

type capture struct {
	mu sync.Mutex
	b  strings.Builder
}

func (c *capture) Write(p []byte) (int, error) {
	c.mu.Lock()
	defer c.mu.Unlock()
	return c.b.Write(p)
}

func (c *capture) token() string {
	c.mu.Lock()
	defer c.mu.Unlock()
	s := c.b.String()
	i := strings.Index(s, tokenPrefix)
	if i < 0 {
		return ""
	}
	rest := strings.TrimSpace(s[i+len(tokenPrefix):])
	if f := strings.Fields(rest); len(f) > 0 {
		return f[0]
	}
	return ""
}

type instance struct {
	srv *http.Server
}

var (
	mu      sync.Mutex
	running *instance
	baseURL string
	token   string
)

// Start launches the embedded web app on a loopback port and returns its URL.
// dataDir holds settings, credentials and caches; downloadDir is the
// server-side library shown in the Files page. Both must be writable by the
// app. On first launch SetupToken returns the one-time admin token.
func Start(dataDir, downloadDir string, preferredPort int) (string, error) {
	mu.Lock()
	defer mu.Unlock()
	if running != nil {
		return baseURL, nil
	}
	if !server.HasUI() {
		return "", errors.New("embedded web UI is missing; build the web assets first")
	}
	dataDir, err := writableDir(dataDir)
	if err != nil {
		return "", fmt.Errorf("data directory: %w", err)
	}
	downloadDir, err = writableDir(downloadDir)
	if err != nil {
		return "", fmt.Errorf("download directory: %w", err)
	}
	if err := os.Setenv("ZLIB_DATA_DIR", dataDir); err != nil {
		return "", err
	}
	if err := os.Setenv("ZLIB_DOWNLOAD_DIR", downloadDir); err != nil {
		return "", err
	}

	out := &capture{}
	handler, err := cli.NewWebHandler(downloadDir, out)
	if err != nil {
		return "", err
	}
	if preferredPort < 0 || preferredPort > 65535 {
		preferredPort = 0
	}
	ln, err := net.Listen("tcp4", net.JoinHostPort("127.0.0.1", strconv.Itoa(preferredPort)))
	if err != nil && preferredPort != 0 {
		// The preferred port may belong to another local listener. The app only
		// needs one reachable loopback port, so let the kernel pick a free one.
		ln, err = net.Listen("tcp4", "127.0.0.1:0")
	}
	if err != nil {
		return "", err
	}
	srv := &http.Server{
		Handler:           handler,
		ReadHeaderTimeout: 8 * time.Second,
		ReadTimeout:       30 * time.Second,
		IdleTimeout:       90 * time.Second,
		MaxHeaderBytes:    32 << 10,
	}
	running = &instance{srv: srv}
	baseURL = "http://" + ln.Addr().String() + "/"
	token = out.token()
	go func() {
		if err := srv.Serve(ln); err != nil && !errors.Is(err, http.ErrServerClosed) {
			fmt.Fprintln(os.Stderr, "zlib web server:", err)
		}
	}()
	return baseURL, nil
}

// SetupToken returns the one-time admin setup token for the current run, or
// an empty string when an admin password is already configured.
func SetupToken() string {
	mu.Lock()
	defer mu.Unlock()
	return token
}

// Stop gracefully shuts down the embedded server, if running.
func Stop() {
	mu.Lock()
	inst := running
	running = nil
	baseURL, token = "", ""
	mu.Unlock()
	if inst == nil {
		return
	}
	ctx, cancel := context.WithTimeout(context.Background(), 3*time.Second)
	defer cancel()
	if err := inst.srv.Shutdown(ctx); err != nil {
		_ = inst.srv.Close()
	}
}

func writableDir(dir string) (string, error) {
	if strings.TrimSpace(dir) == "" {
		return "", errors.New("empty path")
	}
	abs, err := filepath.Abs(dir)
	if err != nil {
		return "", err
	}
	if err := os.MkdirAll(abs, 0700); err != nil {
		return "", err
	}
	return abs, nil
}
