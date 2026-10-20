package main

import (
	"bufio"
	"fmt"
	"log"
	"os"
	"strings"
	"time"
)

const defaultSecretsFile = "/app/config/secrets.env"

// Token bersama admin_api ↔ gateway. Di compose nilainya digenerate entrypoint
// admin_api dan ditulis ke volume `admin-config`, jadi gateway menunggu file itu
// muncul alih-alih gagal seketika saat kedua container start bersamaan.
const tokenWaitTimeout = 90 * time.Second

type config struct {
	Port          string
	AdminAPIURL   string
	InternalToken string
}

func loadConfig() (config, error) {
	cfg := config{
		Port:          envOr("PORT", defaultPort),
		AdminAPIURL:   strings.TrimRight(envOr("ADMIN_API_INTERNAL_URL", defaultAdminAPIURL), "/"),
		InternalToken: strings.TrimSpace(os.Getenv("WS_INTERNAL_TOKEN")),
	}

	if cfg.InternalToken != "" {
		return cfg, nil
	}

	secretsFile := envOr("SECRETS_FILE", defaultSecretsFile)
	deadline := time.Now().Add(tokenWaitTimeout)
	warned := false

	for {
		if token, err := readSecret(secretsFile, "WS_INTERNAL_TOKEN"); err == nil && token != "" {
			cfg.InternalToken = token
			return cfg, nil
		}

		if time.Now().After(deadline) {
			return cfg, fmt.Errorf(
				"WS_INTERNAL_TOKEN tidak ada di environment maupun di %s; isi .env atau biarkan admin_api membuatnya",
				secretsFile,
			)
		}

		if !warned {
			log.Printf("==> menunggu WS_INTERNAL_TOKEN di %s ...", secretsFile)
			warned = true
		}
		time.Sleep(2 * time.Second)
	}
}

func envOr(key, fallback string) string {
	if value := strings.TrimSpace(os.Getenv(key)); value != "" {
		return value
	}
	return fallback
}

// readSecret mengambil satu nilai dari file `KEY=VALUE` yang ditulis entrypoint
// admin_api (secrets.env). Nilai boleh dikutip; baris komentar diabaikan.
func readSecret(path, key string) (string, error) {
	file, err := os.Open(path)
	if err != nil {
		return "", err
	}
	defer file.Close()

	scanner := bufio.NewScanner(file)
	scanner.Buffer(make([]byte, 0, 64*1024), 1024*1024)

	for scanner.Scan() {
		line := strings.TrimSpace(scanner.Text())
		if line == "" || strings.HasPrefix(line, "#") {
			continue
		}

		name, value, found := strings.Cut(line, "=")
		if !found || strings.TrimSpace(name) != key {
			continue
		}

		return strings.Trim(strings.TrimSpace(value), `"'`), nil
	}

	if err := scanner.Err(); err != nil {
		return "", err
	}
	return "", fmt.Errorf("%s tidak memuat %s", path, key)
}
