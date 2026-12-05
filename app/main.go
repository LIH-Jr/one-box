// A tiny app to deploy: says which slot (blue/green) and version answered.
package main

import (
	"encoding/json"
	"flag"
	"log"
	"net/http"
	"os"
	"time"
)

// Set at build time: -ldflags "-X main.version=<sha>".
var version = "dev"

type info struct {
	Status  string `json:"status"`
	Color   string `json:"color"`
	Version string `json:"version"`
}

func handler(color string) http.Handler {
	mux := http.NewServeMux()
	mux.HandleFunc("GET /health", func(w http.ResponseWriter, _ *http.Request) {
		w.Header().Set("Content-Type", "application/json")
		_ = json.NewEncoder(w).Encode(info{Status: "ok", Color: color, Version: version})
	})
	mux.HandleFunc("GET /", func(w http.ResponseWriter, _ *http.Request) {
		w.Header().Set("Content-Type", "text/plain; charset=utf-8")
		_, _ = w.Write([]byte("One-box is live · " + color + " · " + version + "\n"))
	})
	return mux
}

// healthcheck lets the scratch image check itself (no curl inside).
func healthcheck(addr string) int {
	c := http.Client{Timeout: 2 * time.Second}
	res, err := c.Get("http://127.0.0.1" + addr + "/health")
	if err != nil || res.StatusCode != http.StatusOK {
		return 1
	}
	return 0
}

func main() {
	check := flag.Bool("healthcheck", false, "probe /health and exit")
	flag.Parse()
	addr := ":8080"
	if *check {
		os.Exit(healthcheck(addr))
	}
	color := os.Getenv("COLOR")
	if color == "" {
		color = "local"
	}
	log.Printf("listening on %s (%s, %s)", addr, color, version)
	srv := &http.Server{Addr: addr, Handler: handler(color), ReadHeaderTimeout: 5 * time.Second}
	log.Fatal(srv.ListenAndServe())
}
