import { defineConfig, devices } from '@playwright/test';

const ci = Boolean(process.env['CI']);
const port = process.env['MINESWEEPER_HTTP_PORT'] ?? '3000';
const baseURL = `http://localhost:${port}`;

// See https://playwright.dev/docs/test-configuration.
export default defineConfig({
  testDir: './e2e',
  // Each test is a whole game, which takes longer than the default 30 seconds
  // in slower browsers.
  timeout: 60_000,
  fullyParallel: true,
  // Fail the build on CI if a test.only was left in the source code.
  forbidOnly: ci,
  retries: ci ? 2 : 0,
  reporter: ci ? [['github'], ['html', { open: 'never' }]] : 'html',
  use: {
    baseURL,
    // The previous games are displayed in the browser's time zone, and the
    // tests compare them with times from the database, which are in UTC.
    timezoneId: 'UTC',
    trace: 'on-first-retry'
  },
  projects: [
    {
      name: 'chromium',
      use: { ...devices['Desktop Chrome'] }
    },
    {
      name: 'firefox',
      use: { ...devices['Desktop Firefox'] }
    },
    {
      name: 'webkit',
      use: { ...devices['Desktop Safari'] }
    }
  ],
  // Runs the application in production mode with Docker Compose, or uses the
  // one already running locally. In CI, the image is built beforehand, with a
  // cache. If a container stops, for example because the application cannot
  // connect to its database, Compose exits and the tests fail right away
  // instead of waiting for the timeout.
  webServer: {
    command: `docker compose up${ci ? '' : ' --build'} --abort-on-container-exit`,
    url: baseURL,
    reuseExistingServer: !ci,
    timeout: 10 * 60_000,
    gracefulShutdown: { signal: 'SIGTERM', timeout: 30_000 }
  }
});
