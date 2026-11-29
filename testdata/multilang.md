# Fernwick Developer Guide

This is the developer guide for Fernwick, a service for booking plots in community gardens and keeping them watered. It walks through the server, the web and mobile apps, the sensors in the gardens, the analytics and the day-to-day operations, with real code from the repository. Each section shows the patterns we use most in that language.

## 1. Overview

Fernwick is made of the following parts.

| Part | Language | What it does |
| --- | --- | --- |
| API server | Go | Gardens, plots and bookings |
| Notifier | Rust | Reminders by email, push and SMS |
| Web app | TypeScript, React | Booking plots in the browser |
| Android app | Kotlin | The app for Android phones |
| iOS app | Swift | The app for iPhone and iPad |
| Sensor firmware and gateway | C, C++ | Soil moisture readings from the plots |
| Billing and partners | C#, Java | Invoices, and reports for partner councils |
| Analytics | Python, R | Watering habits and occupancy reports |
| Old admin pages | PHP, Ruby | Internal tools (being replaced) |

> Before you add a new part, write a short design document and have it reviewed.

## 2. Setting up

First, get the repository and the tools. The script below works on both macOS and Linux.

```bash
#!/usr/bin/env bash
# Prepare a development checkout of Fernwick.
set -euo pipefail

REPO_URL="https://git.fernwick.example.com/fernwick/fernwick.git"
WORKDIR="${HOME}/src/fernwick"
REQUIRED=(go cargo node docker)

if [[ ! -d "$WORKDIR" ]]; then
  git clone --depth 50 "$REPO_URL" "$WORKDIR"
fi
cd "$WORKDIR"

missing=0
for cmd in "${REQUIRED[@]}"; do
  if ! command -v "$cmd" >/dev/null 2>&1; then
    printf 'error: %s is not installed\n' "$cmd" >&2
    missing=$((missing + 1))
  fi
done
(( missing == 0 )) || exit 1

go mod download
(cd web && npm ci --no-audit)

cat <<EOF > .env.local
DATABASE_URL=postgres://fernwick:fernwick@localhost:5432/fernwick
REDIS_URL=redis://localhost:6379/0
LOG_LEVEL=${LOG_LEVEL:-debug}
EOF

echo "Ready: $(date '+%Y-%m-%d %H:%M:%S')"
```

When the script has finished, start the databases and the API server, and check that it answers. A first session looks like this.

```console
$ make dev
docker compose up -d postgres redis
[+] Running 2/2
 - Container fernwick-postgres-1  Started
 - Container fernwick-redis-1     Started
go run ./cmd/fernwick-api --config config/dev.toml &
$ curl -s http://localhost:8080/healthz
{"status":"ok","version":"0.0.0-dev","database":"up"}
$ fernwick plots list --garden riverside
ID     NAME         SIZE    STATUS
P-101  Bed North    6 m2    booked
P-102  Bed South    6 m2    free
P-207  Greenhouse   12 m2   maintenance
$ fernwick plots book P-102 --from 2026-03-01 --to 2026-10-31
booking 90412 confirmed (reminders at 48h and 6h)
$ fernwick plots book P-101 --from 2026-03-01 --to 2026-10-31
error: plot P-101 is already booked for these dates
$ echo $?
3
```

## 3. Configuration

### 3.1 The server

The settings of the server are kept in TOML files. Any value can be overridden with an environment variable.

```toml
# config/default.toml: defaults for every environment.
# Values can be overridden with FERNWICK_* environment variables.

title = "Fernwick"
version = "2.4.0"

[server]
addr = ":8080"
read_timeout = "5s"
max_body_bytes = 1_048_576
trusted_proxies = ["10.0.0.0/8", "192.168.0.0/16"]

[database]
url = "postgres://fernwick@db.internal:5432/fernwick"
max_open_conns = 20
max_idle_conns = 5

[booking]
season_start = 2026-03-01
season_end = 2026-10-31
max_plots_per_member = 2
waitlist_enabled = true
reminder_hours = [48, 6]

[features]
watering_schedule = true
sensor_alerts = { enabled = true, threshold = 0.18 }
shared_tools = false

[[gardens]]
slug = "riverside"
name = "Riverside Community Garden"
plots = 42
timezone = "Europe/London"
```

### 3.2 Deployment

The API server runs on a Kubernetes cluster. Its deployment is described in YAML.

```yaml
# deploy/api.yaml: the API server on the cluster
apiVersion: apps/v1
kind: Deployment
metadata:
  name: fernwick-api
  labels:
    app: fernwick-api
spec:
  replicas: 3
  selector:
    matchLabels:
      app: fernwick-api
  template:
    metadata:
      labels:
        app: fernwick-api
    spec:
      containers:
        - name: api
          image: registry.fernwick.example.com/api:2.4.0
          args: ["--config", "/etc/fernwick/prod.toml"]
          ports:
            - containerPort: 8080
          env:
            - name: LOG_LEVEL
              value: info
          resources:
            requests: { cpu: 250m, memory: 256Mi }
            limits: { cpu: "1", memory: 512Mi }
          readinessProbe:
            httpGet: { path: /healthz, port: 8080 }
            periodSeconds: 10
```

### 3.3 The sensor gateways

Each garden shed has a small gateway that collects the readings of the sensors and sends them to the server. Its settings are in an INI file, with one section per sensor.

```ini
; /etc/fernwick/gateway.ini
; Settings for the sensor gateway that runs in each garden shed.

[gateway]
id = riverside-01
garden = riverside
log_level = info
log_file = /var/log/fernwick/gateway.log

[uplink]
url = https://ingest.fernwick.example.com/v1/readings
batch_size = 50
flush_interval = 30s
retry_max = 5
; The token is read from a file, never written here.
token_file = /etc/fernwick/token

[radio]
frequency_mhz = 868.1
spreading_factor = 9
tx_power_dbm = 14

[sensor "P-101"]
type = soil-moisture
calibration_dry = 3120
calibration_wet = 1350

[sensor "P-102"]
type = soil-moisture
calibration_dry = 3090
calibration_wet = 1402

[sensor "greenhouse"]
type = temperature-humidity
interval = 300
alert_above_c = 35.5
```

## 4. Building

### 4.1 Container images

The services are shipped as container images. The build stage compiles the program, and the final image contains only the binary and its configuration.

```dockerfile
# syntax=docker/dockerfile:1.7
# Build the API server in one stage and run it from a small image.

ARG GO_VERSION=1.26
FROM golang:${GO_VERSION}-bookworm AS build
WORKDIR /src

# Download the modules first, so that this layer is cached.
COPY go.mod go.sum ./
RUN --mount=type=cache,target=/go/pkg/mod go mod download

COPY . .
ARG VERSION=dev
RUN CGO_ENABLED=0 GOOS=linux go build \
      -trimpath \
      -ldflags "-s -w -X main.version=${VERSION}" \
      -o /out/fernwick-api ./cmd/fernwick-api

FROM debian:bookworm-slim
RUN apt-get update \
 && apt-get install -y --no-install-recommends ca-certificates tzdata \
 && rm -rf /var/lib/apt/lists/* \
 && useradd --system --uid 10001 fernwick
COPY --from=build /out/fernwick-api /usr/local/bin/fernwick-api
COPY config/ /etc/fernwick/
ENV FERNWICK_ENV=production \
    TZ=UTC
EXPOSE 8080
USER fernwick
HEALTHCHECK --interval=30s CMD ["fernwick-api", "healthcheck"]
ENTRYPOINT ["/usr/local/bin/fernwick-api"]
CMD ["--config", "/etc/fernwick/prod.toml"]
```

### 4.2 Common tasks

The tasks that everyone runs are in the Makefile at the top of the repository. Each one has a short comment after `##`.

```makefile
# Makefile: common tasks for the whole repository.
VERSION ?= $(shell git describe --tags --always --dirty)
GO      ?= go
SERVICES := api notifier gateway
LDFLAGS := -s -w -X main.version=$(VERSION)

.PHONY: all build test lint dev clean

all: lint test build ## Lint, test and build everything

build: $(addprefix bin/fernwick-,$(SERVICES)) ## Build the Go services

bin/fernwick-%: $(shell find . -name '*.go' -not -path './web/*')
	@mkdir -p $(@D)
	$(GO) build -trimpath -ldflags "$(LDFLAGS)" -o $@ ./cmd/fernwick-$*

test: ## Run the tests with the race detector
	$(GO) test -race -count=1 ./...
	cd notifier && cargo test --quiet

lint: ## Check formatting and run vet
	@test -z "$$(gofmt -l .)" || { echo "run gofmt"; exit 1; }
	$(GO) vet ./...

dev: ## Start the databases and the API server
	docker compose up -d postgres redis
	$(GO) run ./cmd/fernwick-api --config config/dev.toml &

clean:
	rm -rf bin web/dist
```

## 5. The database

The data lives in PostgreSQL. The tables of plots and bookings, and a query that the plot map uses, look like this.

```sql
-- Schema for plots and bookings (PostgreSQL).
CREATE TABLE plots (
    id         BIGSERIAL PRIMARY KEY,
    garden_id  BIGINT NOT NULL REFERENCES gardens (id) ON DELETE CASCADE,
    code       VARCHAR(16) NOT NULL,
    area_m2    NUMERIC(6, 2) NOT NULL CHECK (area_m2 > 0),
    status     VARCHAR(16) NOT NULL DEFAULT 'free',
    UNIQUE (garden_id, code)
);

CREATE TABLE bookings (
    id         BIGSERIAL PRIMARY KEY,
    plot_id    BIGINT NOT NULL REFERENCES plots (id),
    member_id  BIGINT NOT NULL,
    starts_on  DATE NOT NULL,
    ends_on    DATE NOT NULL,
    cancelled  BOOLEAN NOT NULL DEFAULT FALSE,
    CHECK (ends_on > starts_on)
);

CREATE INDEX bookings_member_idx ON bookings (member_id) WHERE NOT cancelled;

/* Free plots per garden today, largest area first. */
SELECT g.name, COUNT(p.id) AS free_plots, SUM(p.area_m2) AS free_area
FROM gardens AS g
JOIN plots AS p ON p.garden_id = g.id
LEFT JOIN bookings AS b
       ON b.plot_id = p.id
      AND NOT b.cancelled
      AND CURRENT_DATE BETWEEN b.starts_on AND b.ends_on
WHERE b.id IS NULL AND p.status = 'free'
GROUP BY g.name
ORDER BY free_area DESC
LIMIT 10;
```

## 6. The API server

### 6.1 Handlers

The API server is written in Go. Each handler checks its input, gives the store a deadline, and turns errors into HTTP status codes.

```go
package booking

import (
	"context"
	"encoding/json"
	"errors"
	"net/http"
	"time"
)

// ErrPlotTaken is returned when the plot is already booked for the dates.
var ErrPlotTaken = errors.New("booking: plot already taken")

// Booking is one member's reservation of a plot.
type Booking struct {
	ID       int64     `json:"id"`
	PlotID   int64     `json:"plot_id"`
	StartsOn time.Time `json:"starts_on"`
}

// Handler serves POST /v1/bookings.
type Handler struct {
	Create  func(context.Context, *Booking) error
	Timeout time.Duration
}

func (h *Handler) ServeHTTP(w http.ResponseWriter, r *http.Request) {
	var b Booking
	if err := json.NewDecoder(r.Body).Decode(&b); err != nil {
		http.Error(w, "bad request: "+err.Error(), http.StatusBadRequest)
		return
	}
	ctx, cancel := context.WithTimeout(r.Context(), h.Timeout)
	defer cancel()

	switch err := h.Create(ctx, &b); {
	case errors.Is(err, ErrPlotTaken):
		http.Error(w, err.Error(), http.StatusConflict)
	case err != nil:
		http.Error(w, "internal error", 500)
	default:
		w.WriteHeader(http.StatusCreated)
		_ = json.NewEncoder(w).Encode(b)
	}
}
```

### 6.2 Readings from the gateways

The gateways send their readings over gRPC. The messages and the service are defined with Protocol Buffers, and the Go and C++ code is generated from these files.

```protobuf
// proto/fernwick/sensors/v1/readings.proto
syntax = "proto3";

package fernwick.sensors.v1;

import "google/protobuf/timestamp.proto";

option go_package = "fernwick.example.com/gen/sensors/v1;sensorsv1";

// SensorKind is what a sensor measures.
enum SensorKind {
  SENSOR_KIND_UNSPECIFIED = 0;
  SENSOR_KIND_SOIL_MOISTURE = 1;
  SENSOR_KIND_TEMPERATURE = 2;
}

// Reading is one measurement sent by a gateway.
message Reading {
  string sensor_id = 1;
  SensorKind kind = 2;
  double value = 3;
  google.protobuf.Timestamp measured_at = 4;
  map<string, string> labels = 5;
  reserved 6;
  reserved "battery";
}

message UploadRequest {
  string gateway_id = 1;
  repeated Reading readings = 2;
}

message UploadResponse {
  uint32 accepted = 1;
  optional string retry_after = 2;
}

message WatchRequest {
  string garden = 1;
}

service ReadingService {
  // Upload stores a batch of readings.
  rpc Upload(UploadRequest) returns (UploadResponse);
  // Watch streams the readings of one garden as they arrive.
  rpc Watch(WatchRequest) returns (stream Reading) {}
}
```

### 6.3 The GraphQL schema

The web and mobile apps read data through GraphQL. The schema, and a query that the plot list sends, are below.

```graphql
# schema.graphql: the API used by the web and mobile apps.
scalar Date

"A community garden with plots to book."
type Garden {
  id: ID!
  slug: String!
  name: String!
  plots(status: PlotStatus = FREE, first: Int = 20, after: String): PlotConnection!
}

enum PlotStatus {
  FREE
  BOOKED
  MAINTENANCE
}

type Plot {
  id: ID!
  code: String!
  areaM2: Float!
  status: PlotStatus!
  moisture: Float @deprecated(reason: "Use the readings API.")
}

type PlotConnection {
  nodes: [Plot!]!
  endCursor: String
  hasNextPage: Boolean!
}

type Booking {
  id: ID!
  plot: Plot!
  startsOn: Date!
  endsOn: Date!
}

type Query {
  garden(slug: String!): Garden
  myBookings: [Booking!]!
}

type Mutation {
  bookPlot(plotId: ID!, startsOn: Date!, endsOn: Date!): Booking!
}

query FreePlots($slug: String!, $after: String) {
  garden(slug: $slug) {
    name
    plots(status: FREE, after: $after) {
      nodes { id code areaM2 }
      endCursor
    }
  }
}
```

### 6.4 The REST API

Partners and scripts use the REST API instead. A booking is made with one request. Send an `Idempotency-Key`, so that a request sent twice books only once.

```http
POST /v1/bookings HTTP/1.1
Host: api.fernwick.example.com
Authorization: Bearer eyJhbGciOiJFUzI1NiJ9.eyJzdWIiOiI1NTMxIn0.c2lnbmF0dXJl
Content-Type: application/json
Accept: application/json
Accept-Language: en-GB
Idempotency-Key: 6f1c2a90-3b7e-4d55-9a0e-7c2f8e41d3b2
User-Agent: FernwickWeb/2.4.0
Content-Length: 121

{
  "plot_id": 102,
  "member_id": 5531,
  "starts_on": "2026-03-01",
  "ends_on": "2026-10-31",
  "reminders": [48, 6]
}
```

The server answers with `201 Created` and the new booking in JSON.

```json
{
  "id": 90412,
  "status": "confirmed",
  "plot": {
    "id": 102,
    "code": "P-102",
    "garden": "riverside",
    "area_m2": 6.0
  },
  "member_id": 5531,
  "starts_on": "2026-03-01",
  "ends_on": "2026-10-31",
  "price": { "amount": 4500, "currency": "GBP", "discounted": false },
  "reminders": [48, 6],
  "watering_slot": null,
  "links": {
    "self": "/v1/bookings/90412",
    "cancel": "/v1/bookings/90412/cancel"
  },
  "warnings": []
}
```

## 7. The notifier

The notifier sends the reminders before a booking starts. It is written in Rust. Sending can fail in several ways, so the errors are an enum.

```rust
//! The notifier sends reminders before a booking starts.
use std::collections::HashMap;
use std::fmt;

#[derive(Debug, Clone)]
pub enum Channel {
    Email { address: String },
    Push { device_token: String },
    Sms(String),
}

pub struct Reminder {
    pub booking_id: u64,
    pub channel: Channel,
    pub hours_before: u32,
}

#[derive(Debug)]
pub enum SendError {
    Timeout(u64),
    Rejected { code: u16 },
}

impl fmt::Display for SendError {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        match self {
            SendError::Timeout(s) => write!(f, "timed out after {s}s"),
            SendError::Rejected { code } => write!(f, "rejected with code {code}"),
        }
    }
}

/// Sends the reminders and counts the failures per channel.
pub fn send_all<F>(send: F, reminders: &[Reminder]) -> HashMap<&'static str, usize>
where
    F: Fn(&Reminder) -> Result<(), SendError>,
{
    let mut failures = HashMap::new();
    for r in reminders.iter().filter(|r| r.hours_before > 0) {
        if send(r).is_err() {
            let kind = match r.channel {
                Channel::Email { .. } => "email",
                Channel::Push { .. } => "push",
                Channel::Sms(_) => "sms",
            };
            *failures.entry(kind).or_insert(0) += 1;
        }
    }
    failures
}
```

## 8. The web app

### 8.1 TypeScript

The API calls of the web app have types, including the failures, so that the screens have to handle them.

```typescript
// web/src/api/bookings.ts
export type PlotStatus = "free" | "booked" | "maintenance";

export interface Plot {
  id: number;
  code: string;
  areaM2: number;
  status: PlotStatus;
}

export type Result<T> =
  | { ok: true; value: T }
  | { ok: false; status: number; message: string };

const BASE_URL = "https://api.fernwick.example.com/v1";

const isoDay = (d: Date): string => d.toISOString().slice(0, 10);

export async function bookPlot<T = { id: number }>(
  plotId: number,
  startsOn: Date,
  endsOn: Date,
): Promise<Result<T>> {
  const res = await fetch(`${BASE_URL}/bookings`, {
    method: "POST",
    headers: { "Content-Type": "application/json" },
    body: JSON.stringify({ plot_id: plotId, starts_on: isoDay(startsOn), ends_on: isoDay(endsOn) }),
  });
  if (!res.ok) {
    return { ok: false, status: res.status, message: await res.text() };
  }
  return { ok: true, value: (await res.json()) as T };
}

export function freeArea(plots: readonly Plot[]): number {
  return plots.filter((p) => p.status === "free").reduce((sum, p) => sum + p.areaM2, 0);
}
```

### 8.2 The service worker

Gardens often have a poor signal. A service worker, in plain JavaScript, keeps the plot map usable without a connection.

```javascript
// web/public/sw.js: keeps the plot map usable without a connection.
const CACHE = "fernwick-v24";
const PRECACHE = ["/", "/index.html", "/app.css", "/app.js"];
const STATIC = /\.(css|js|svg|png|woff2)$/i;

self.addEventListener("install", (event) => {
  event.waitUntil(caches.open(CACHE).then((cache) => cache.addAll(PRECACHE)));
});

/**
 * Network first for the API, cache first for static files.
 */
self.addEventListener("fetch", (event) => {
  const { request } = event;
  const url = new URL(request.url);
  if (request.method !== "GET") return;

  if (url.pathname.startsWith("/v1/")) {
    event.respondWith(
      fetch(request)
        .then((res) => {
          const copy = res.clone();
          caches.open(CACHE).then((c) => c.put(request, copy));
          return res;
        })
        .catch(() => caches.match(request)),
    );
  } else if (STATIC.test(url.pathname)) {
    event.respondWith(caches.match(request).then((hit) => hit ?? fetch(request)));
  }
});
```

### 8.3 Components

The screens are React components. The list of plots loads the plots of a garden and lets the member book a free one.

```jsx
// web/src/components/PlotList.jsx
import { useEffect, useState } from "react";
import { bookPlot } from "../api/bookings";

function StatusBadge({ status }) {
  const label = { free: "Free", booked: "Booked", maintenance: "Closed" }[status];
  return <span className={`badge badge-${status}`}>{label}</span>;
}

export default function PlotList({ garden, season, onBooked }) {
  const [plots, setPlots] = useState([]);
  const [error, setError] = useState(null);

  useEffect(() => {
    fetch(`/v1/gardens/${garden}/plots`)
      .then((res) => res.json())
      .then(setPlots)
      .catch((err) => setError(err.message));
  }, [garden]);

  async function book(plot) {
    const result = await bookPlot(plot.id, season.start, season.end);
    result.ok ? onBooked(result.value) : setError(result.message);
  }

  if (error) return <p role="alert">Could not load the plots: {error}</p>;

  return (
    <ul className="plot-list">
      {plots.map((plot) => (
        <li key={plot.id}>
          <strong>{plot.code}</strong> ({plot.areaM2} m&sup2;) <StatusBadge status={plot.status} />
          {plot.status === "free" && <button onClick={() => book(plot)}>Book</button>}
        </li>
      ))}
    </ul>
  );
}
```

### 8.4 HTML

The server renders the first view of each garden page in HTML, so that it shows before the scripts load.

```html
<!DOCTYPE html>
<html lang="en">
<head>
  <meta charset="utf-8">
  <title>Riverside Community Garden - Fernwick</title>
  <link rel="stylesheet" href="/app.css">
  <script type="module" src="/app.js"></script>
  <script>document.documentElement.className = "js";</script>
</head>
<body>
  <!-- The header is the same on every page. -->
  <header class="site-header">
    <a href="/" class="logo"><img src="/icons/logo.svg" alt="Fernwick" width="32"></a>
    <nav aria-label="Main">
      <a href="/gardens">Gardens</a>
      <a href="/bookings" aria-current="page">My bookings</a>
    </nav>
  </header>
  <main id="plots" data-garden="riverside">
    <h1>Riverside Community Garden</h1>
    <table class="plots">
      <tr><th>Plot</th><th>Size</th><th>Status</th></tr>
      <tr><td>P-102</td><td>6 m&sup2;</td><td><span class="badge badge-free">Free</span></td></tr>
    </table>
  </main>
  <footer>&copy; 2026 Fernwick &middot; <a href="/privacy">Privacy</a></footer>
</body>
</html>
```

### 8.5 Styles

The base styles are plain CSS, with the colors in custom properties.

```css
/* web/public/app.css: base styles */
:root {
  --green-600: #2f7d4a;
  --green-100: #e3f4e8;
  --radius: 6px;
  --font: system-ui, -apple-system, "Segoe UI", sans-serif;
}

*,
*::before,
*::after {
  box-sizing: border-box;
}

body {
  margin: 0;
  font: 16px/1.5 var(--font);
  color: #1d2a22;
  background: #fbfcfa;
}

.site-header {
  display: flex;
  justify-content: space-between;
  padding: 0.75rem 1.5rem;
  border-bottom: 1px solid rgba(0, 0, 0, 0.08);
}

.plots {
  width: 100%;
  border-collapse: collapse;
}

.plots tr:nth-child(even) {
  background-color: var(--green-100);
}

.badge {
  display: inline-block;
  padding: 2px 8px;
  border-radius: var(--radius);
  font-size: 0.875rem;
  font-weight: 600;
}

.badge-free { background: var(--green-600); color: #fff; }

@media (max-width: 600px) {
  .site-header { flex-direction: column; gap: 0.5rem; }
  .plots th:nth-child(2) { display: none; }
}
```

The larger components, such as the booking calendar, are written in SCSS.

```scss
// web/src/styles/_calendar.scss: the booking calendar
@use "sass:math";
@use "sass:map";

$cell-size: 2.5rem !default;
$colors: (
  free: #2f7d4a,
  booked: #8a8f8c,
  selected: #d98e04,
);

@mixin cell-state($state) {
  background: map.get($colors, $state);
  color: if($state == booked, #fff, #000);
}

.calendar {
  display: grid;
  grid-template-columns: repeat(7, $cell-size);
  gap: math.div($cell-size, 10);

  &__day {
    width: $cell-size;
    line-height: $cell-size;
    text-align: center;
    border-radius: 50%;
    cursor: pointer;

    @each $state in map.keys($colors) {
      &--#{$state} {
        @include cell-state($state);
      }
    }

    &:hover:not(&--booked) {
      outline: 2px solid map.get($colors, selected);
    }
  }

  %label {
    font-size: 0.75rem;
    text-transform: uppercase;
  }

  &__weekday {
    @extend %label;
    opacity: 0.7;
  }

  @media (max-width: 480px) {
    grid-template-columns: repeat(7, 1fr);
  }
}
```

## 9. The mobile apps

### 9.1 Android

The Android app is written in Kotlin. A view model holds the state of each screen, and coroutines load the data.

```kotlin
// android/app/src/main/java/com/fernwick/app/BookingsViewModel.kt
package com.fernwick.app

import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.launch
import java.time.LocalDate

data class Booking(val id: Long, val plotCode: String, val endsOn: LocalDate)

sealed interface UiState {
    object Loading : UiState
    data class Loaded(val bookings: List<Booking>) : UiState
    data class Failed(val message: String) : UiState
}

interface BookingRepository {
    suspend fun myBookings(): List<Booking>
    suspend fun cancel(id: Long): Boolean
}

class BookingsViewModel(private val repo: BookingRepository) : ViewModel() {
    val state = MutableStateFlow<UiState>(UiState.Loading)

    fun refresh() = viewModelScope.launch {
        state.value = try {
            UiState.Loaded(repo.myBookings().filter { it.endsOn >= LocalDate.now() })
        } catch (e: Exception) {
            UiState.Failed(e.message ?: "Unknown error")
        }
    }

    fun cancel(booking: Booking) = viewModelScope.launch {
        if (repo.cancel(booking.id)) refresh()
        else state.value = UiState.Failed("Could not cancel ${booking.plotCode}")
    }
}
```

### 9.2 iOS

The iOS app is written in Swift. The stores load data with `async` and `await`, and publish it to the views.

```swift
// ios/Fernwick/PlotStore.swift
import Foundation

enum PlotStatus: String, Codable { case free, booked, maintenance }

struct Plot: Identifiable, Codable {
    let id: Int
    let code: String
    let areaM2: Double
    var status: PlotStatus
}

enum APIError: Error {
    case badStatus(Int)
    case decoding(Error)
}

@MainActor
final class PlotStore: ObservableObject {
    @Published private(set) var plots: [Plot] = []
    @Published var lastError: APIError?

    private let baseURL = URL(string: "https://api.fernwick.example.com/v1")!

    func load(garden: String) async {
        let url = baseURL.appending(path: "gardens/\(garden)/plots")
        do {
            let (data, response) = try await URLSession.shared.data(from: url)
            let status = (response as? HTTPURLResponse)?.statusCode ?? -1
            guard (200..<300).contains(status) else {
                lastError = .badStatus(status)
                return
            }
            plots = try JSONDecoder().decode([Plot].self, from: data)
        } catch {
            lastError = .decoding(error)
        }
    }

    var freeArea: Double {
        plots.filter { $0.status == .free }.reduce(0) { $0 + $1.areaM2 }
    }
}
```

## 10. The sensors

### 10.1 Firmware

The soil moisture sensors run firmware in C. It averages several samples, scales them with the calibration of each sensor, and sends a short JSON message by radio.

```c
/* firmware/moisture.c: reads the soil moisture sensor. */
#include <stdint.h>
#include <stdbool.h>
#include <stdio.h>

#define SAMPLE_COUNT   8
#define DRY_THRESHOLD  0.18f

typedef struct {
    uint16_t raw_dry;   /* ADC value in dry air */
    uint16_t raw_wet;   /* ADC value in water */
} calibration_t;

extern uint16_t adc_read(uint8_t channel);
extern void radio_send(const char *payload, size_t len);

static float read_moisture(uint8_t channel, const calibration_t *cal)
{
    uint32_t sum = 0;
    for (int i = 0; i < SAMPLE_COUNT; i++)
        sum += adc_read(channel) & 0x0FFFu;
    float raw = (float)sum / SAMPLE_COUNT;
    float f = (cal->raw_dry - raw) / (float)(cal->raw_dry - cal->raw_wet);
    return f < 0.0f ? 0.0f : (f > 1.0f ? 1.0f : f);
}

bool report(const char *sensor_id, uint8_t channel, const calibration_t *cal)
{
    char buf[64];
    float m = read_moisture(channel, cal);
    int n = snprintf(buf, sizeof buf, "{\"id\":\"%s\",\"m\":%.3f,\"dry\":%d}",
                     sensor_id, m, m < DRY_THRESHOLD);
    if (n <= 0 || (size_t)n >= sizeof buf)
        return false;
    radio_send(buf, (size_t)n);
    return true;
}
```

### 10.2 The gateway

The gateway is written in C++. It collects the readings and sends them in batches, when a batch is full or old enough.

```cpp
// gateway/src/batcher.hpp: collects readings and sends them in batches.
#pragma once

#include <chrono>
#include <functional>
#include <mutex>
#include <string>
#include <vector>

namespace fernwick::gateway {

struct Reading {
    std::string sensor_id;
    double value = 0.0;
};

class Batcher {
public:
    using Flush = std::function<bool(const std::vector<Reading>&)>;
    using Clock = std::chrono::steady_clock;

    Batcher(std::size_t max_size, std::chrono::seconds max_age, Flush flush)
        : max_size_{max_size}, max_age_{max_age}, flush_{std::move(flush)} {}

    void add(Reading r) {
        std::lock_guard<std::mutex> lock{mu_};
        if (pending_.empty()) started_ = Clock::now();
        pending_.push_back(std::move(r));
        if (pending_.size() >= max_size_ || Clock::now() - started_ >= max_age_) {
            if (flush_(pending_)) pending_.clear();  // else retry with the next one
        }
    }

private:
    std::size_t max_size_;
    std::chrono::seconds max_age_;
    Flush flush_;
    std::mutex mu_;
    std::vector<Reading> pending_;
    Clock::time_point started_{};
};

}  // namespace fernwick::gateway
```

## 11. Billing and partners

### 11.1 Invoices

Invoices are made by a service in C#. Members on a concession plan, and schools, get a discount.

```csharp
// Billing/InvoiceService.cs
using System;
using System.Linq;
using System.Threading.Tasks;

namespace Fernwick.Billing;

public enum PlanKind { Standard, Concession, School }

public record InvoiceLine(string Description, int Quantity, decimal UnitPrice)
{
    public decimal Total => Quantity * UnitPrice;
}

public interface IPaymentGateway
{
    Task<bool> ChargeAsync(long memberId, decimal amount, string currency);
}

public sealed class InvoiceService(IPaymentGateway payments)
{
    public static decimal Discount(PlanKind plan) => plan switch
    {
        PlanKind.Concession => 0.5m,
        PlanKind.School => 0.25m,
        _ => 0m,
    };

    public decimal Total(InvoiceLine[] lines, PlanKind plan)
    {
        var subtotal = lines.Where(l => l.Quantity > 0).Sum(l => l.Total);
        return Math.Round(subtotal * (1 - Discount(plan)), 2);
    }

    public async Task<bool> ChargeAsync(long memberId, InvoiceLine[] lines, PlanKind plan)
    {
        var amount = Total(lines, plan);
        if (amount <= 0) return true; // nothing to pay
        var ok = await payments.ChargeAsync(memberId, amount, currency: "GBP");
        Console.WriteLine($"member {memberId}: {amount:F2} GBP, ok={ok}");
        return ok;
    }
}
```

### 11.2 Reports for councils

The councils that own the gardens receive a report each month. It is built by a service in Java.

```java
// partners/src/main/java/com/fernwick/partners/PlotReport.java
package com.fernwick.partners;

import java.util.List;
import java.util.Map;
import java.util.stream.Collectors;

/** Builds the monthly plot report that partner councils receive. */
public final class PlotReport {

    public record Row(String garden, String plotCode, double areaM2, boolean booked) {
        public Row {
            if (areaM2 <= 0) {
                throw new IllegalArgumentException("area must be positive: " + areaM2);
            }
        }
    }

    private final List<Row> rows;

    public PlotReport(List<Row> rows) {
        this.rows = List.copyOf(rows);
    }

    /** Returns the share of the booked area per garden, from 0.0 to 1.0. */
    public Map<String, Double> occupancy() {
        return rows.stream().collect(Collectors.groupingBy(Row::garden,
                Collectors.collectingAndThen(Collectors.toList(), PlotReport::bookedShare)));
    }

    private static double bookedShare(List<Row> rs) {
        double total = 0, booked = 0;
        for (Row r : rs) {
            total += r.areaM2();
            if (r.booked()) booked += r.areaM2();
        }
        return total == 0 ? 0.0 : booked / total;
    }
}
```

The report is sent as XML, in the format that the councils agreed on.

```xml
<?xml version="1.0" encoding="UTF-8"?>
<!-- Monthly report sent to partner councils. Schema: report-1.2.xsd -->
<report xmlns="https://schemas.fernwick.example.com/report/1.2"
        xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance"
        month="2026-11" generated="2026-11-29T09:00:00Z">
  <garden slug="riverside" plots="42">
    <name>Riverside Community Garden</name>
    <occupancy unit="share">0.86</occupancy>
    <plot code="P-101" area="6.00" status="booked"/>
    <plot code="P-102" area="6.00" status="free"/>
    <plot code="P-207" area="12.00" status="maintenance">
      <note><![CDATA[Greenhouse glass replaced on 12 Nov; open again in December.]]></note>
    </plot>
  </garden>
  <totals plots="42" booked="36" waitlist="13">Riverside &amp; Hilltop</totals>
</report>
```

## 12. Analytics

### 12.1 Watering

The analytics team uses Python to find the plots that dry out most often, from a daily export of the readings.

```python
"""analytics/watering.py: how often the plots dry out."""
import csv
from collections import defaultdict
from dataclasses import dataclass, field
from datetime import date, timedelta

DRY_THRESHOLD = 0.18


@dataclass
class PlotStats:
    readings: list[float] = field(default_factory=list)
    dry_days: int = 0

    @property
    def mean(self) -> float:
        return sum(self.readings) / len(self.readings) if self.readings else 0.0


def load(path: str, since: date) -> dict[str, PlotStats]:
    """Read a CSV export of daily readings and group it by plot."""
    stats = defaultdict(PlotStats)
    with open(path, newline="", encoding="utf-8") as f:
        for row in csv.DictReader(f):
            if date.fromisoformat(row["day"]) < since:
                continue
            value = float(row["moisture"])
            s = stats[row["plot"]]
            s.readings.append(value)
            s.dry_days += value < DRY_THRESHOLD
    return dict(stats)


if __name__ == "__main__":
    stats = load("exports/readings.csv", date.today() - timedelta(days=30))
    worst = sorted(stats.items(), key=lambda kv: kv[1].dry_days, reverse=True)
    for code, s in worst[:5]:
        print(f"{code:<8} {s.dry_days:>3} dry days, mean {s.mean:.2f}")
```

### 12.2 Occupancy

The occupancy of each garden by month is computed in R, and drawn as a chart for the council reports.

```r
# analytics/occupancy.R: occupancy by garden and month
library(dplyr)
library(ggplot2)

bookings <- read.csv("exports/bookings.csv", stringsAsFactors = FALSE)
bookings$starts_on <- as.Date(bookings$starts_on)

# Share of the plots booked, per garden and month
occupancy <- bookings %>%
  filter(!cancelled, starts_on >= as.Date("2026-01-01")) %>%
  mutate(month = format(starts_on, "%Y-%m")) %>%
  group_by(garden, month) %>%
  summarise(booked = n_distinct(plot_id), .groups = "drop") %>%
  left_join(read.csv("exports/gardens.csv"), by = "garden") %>%
  mutate(share = booked / plots)

low <- subset(occupancy, share < 0.5)
if (nrow(low) > 0) {
  message(sprintf("%d garden-months below 50%%", nrow(low)))
}

plot <- ggplot(occupancy, aes(x = month, y = share, group = garden, colour = garden)) +
  geom_line(linewidth = 1) +
  geom_hline(yintercept = 0.5, linetype = "dashed") +
  scale_y_continuous(labels = scales::percent, limits = c(0, 1)) +
  labs(title = "Plot occupancy", x = NULL, y = "Booked") +
  theme_minimal()

ggsave("reports/occupancy.png", plot, width = 8, height = 4.5, dpi = 150)
```

## 13. The old admin pages

Some internal tools have not moved to the new server yet. Fix bugs in them, but do not add features.

### 13.1 PHP

The admin page for plots is written in PHP.

```php
<?php
// admin/plots.php: the old admin page for plots (being replaced).
declare(strict_types=1);

namespace Fernwick\Admin;

use PDO;

final class PlotRepository
{
    public function __construct(private PDO $db) {}

    /** @return list<array{id:int, code:string, status:string}> */
    public function byGarden(string $slug, ?string $status = null): array
    {
        $sql = 'SELECT p.id, p.code, p.status FROM plots p
                JOIN gardens g ON g.id = p.garden_id WHERE g.slug = :slug';
        $params = ['slug' => $slug];
        if ($status !== null) {
            $sql .= ' AND p.status = :status';
            $params['status'] = $status;
        }
        $stmt = $this->db->prepare($sql . ' ORDER BY p.code');
        $stmt->execute($params);
        return $stmt->fetchAll(PDO::FETCH_ASSOC);
    }
}

$repo = new PlotRepository(new PDO($_ENV['DATABASE_DSN'] ?? 'sqlite::memory:'));
foreach ($repo->byGarden($_GET['garden'] ?? 'riverside') as $plot) {
    echo '<tr><td>', htmlspecialchars($plot['code']), "</td><td>{$plot['status']}</td></tr>\n";
}
```

### 13.2 Ruby

The tasks run at the start of each season are Rake tasks in Ruby. This one renews the bookings that members asked to keep.

```ruby
# lib/tasks/season.rake: tasks run at the start of each season
require "date"
require "json"

module Fernwick
  class SeasonRollover
    attr_reader :errors

    LENGTH = 244 # days, from 1 March to 31 October

    def initialize(starts_on: Date.new(Date.today.year, 3, 1))
      @starts_on = starts_on
      @errors = []
    end

    def call(bookings)
      bookings.select { |b| b[:renew] && !b[:cancelled] }.each_with_object([]) do |b, out|
        if b[:member_id].nil?
          @errors << "booking #{b[:id]} has no member"
          next
        end
        out << { plot_id: b[:plot_id], member_id: b[:member_id],
                 starts_on: @starts_on.iso8601, ends_on: (@starts_on + LENGTH).iso8601 }
      end
    end
  end
end

namespace :season do
  desc "Renew the bookings that members asked to keep"
  task :rollover, [:garden] => :environment do |_t, args|
    job = Fernwick::SeasonRollover.new
    rows = job.call(Booking.for_garden(args.fetch(:garden, "riverside")).map(&:to_h))
    puts JSON.pretty_generate(rows)
    warn job.errors.join("\n") unless job.errors.empty?
  end
end
```

## 14. Operations

### 14.1 Garden kiosks

Some gardens have a touch screen in the shed, where members without a phone can book a plot. The kiosks run Windows, and are updated with a PowerShell script.

```powershell
# scripts/Update-Kiosk.ps1: installs a new build on a garden kiosk.
[CmdletBinding(SupportsShouldProcess)]
param(
    [Parameter(Mandatory)]
    [string]$ComputerName,

    [ValidatePattern('^\d+\.\d+\.\d+$')]
    [string]$Version = '2.4.0'
)

$ErrorActionPreference = 'Stop'
$package = "https://downloads.fernwick.example.com/kiosk/FernwickKiosk-$Version.msi"

if (-not (Test-Connection -ComputerName $ComputerName -Count 2 -Quiet)) {
    Write-Error "Kiosk $ComputerName does not answer."
}

if ($PSCmdlet.ShouldProcess($ComputerName, "Install kiosk $Version")) {
    $status = Invoke-Command -ComputerName $ComputerName -ScriptBlock {
        param($Url)
        $path = Join-Path $env:TEMP 'FernwickKiosk.msi'
        Invoke-WebRequest -Uri $Url -OutFile $path -TimeoutSec 120
        $proc = Start-Process msiexec.exe -ArgumentList '/i', $path, '/qn' -Wait -PassThru
        if ($proc.ExitCode -ne 0) {
            throw "msiexec failed with exit code $($proc.ExitCode)"
        }
        (Get-Service -Name 'FernwickKiosk').Status
    } -ArgumentList $package

    Write-Host ("{0}: {1} ({2})" -f $ComputerName, $status, $Version) -ForegroundColor Green
}
```

### 14.2 Reviewing changes

Every change goes through review, with its diff. This one lets each garden set its own limit of plots per member.

```diff
diff --git a/internal/booking/limits.go b/internal/booking/limits.go
index 4f2a91c..b83e0d7 100644
--- a/internal/booking/limits.go
+++ b/internal/booking/limits.go
@@ -12,9 +12,14 @@ import (
-// MaxPlots is the number of plots one member may book in a season.
-const MaxPlots = 2
+// DefaultMaxPlots is the number of plots one member may book in a season.
+const DefaultMaxPlots = 2
 
-func CheckLimit(current int) error {
-	if current >= MaxPlots {
-		return fmt.Errorf("limit of %d plots reached", MaxPlots)
+// CheckLimit reports an error when a member already has max plots.
+// A garden may set its own limit; zero means DefaultMaxPlots.
+func CheckLimit(current, max int) error {
+	if max <= 0 {
+		max = DefaultMaxPlots
+	}
+	if current >= max {
+		return fmt.Errorf("limit of %d plots reached", max)
 	}
 	return nil
 }
```

## 15. Writing documentation

Documents such as this guide, and the release notes, are written in Markdown. Here is an example.

```markdown
---
title: Release notes 2.4.0
date: 2026-11-20
---

# Release notes 2.4.0

## New features

- **Watering rota:** the members of a plot can share a weekly rota
- [x] Reminders 48 and 6 hours before a booking starts
- [ ] Shared tools (planned for 2.5)

## Turning on the rota

1. Open *Settings* on the garden page
2. Choose **Watering** and pick the days
3. Press `Save`

> Older versions of the app (before 2.3) do not show the rota.

| Platform | Minimum version |
| -------- | --------------- |
| Android  | 2.3.0           |
| iOS      | 2.3.1           |

The API adds one field to `Plot`:

    latestReading { value measuredAt }

See [the API changes](https://docs.fernwick.example.com/api/changes#2-4-0) for details,
or run `fernwick sync --dry-run` to try it. Thanks to everyone who sent ~~bugs~~ feedback!
```

Output that should not be colored, such as the output of a command, goes in a `text` block.

```text
$ fernwick sync --verbose
connecting to https://api.fernwick.example.com ... ok
downloaded 42 plots (3 updated, 1 removed)
uploaded 128 readings from 2 gateways
done in 0.38s
```

That is the end of the guide. If anything is unclear, ask in the development channel.
