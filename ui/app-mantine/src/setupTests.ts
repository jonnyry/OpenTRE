import "@testing-library/jest-dom";
import { beforeAll, vi } from "vitest";

// Mock MSAL React globally to avoid real provider state updates during tests
vi.mock("@azure/msal-react", () => {
  const React = require("react");

  return {
    MsalProvider: ({ children }: { children: React.ReactNode }) => React.createElement(React.Fragment, null, children),
    MsalAuthenticationTemplate: ({ children }: { children: React.ReactNode }) => React.createElement(React.Fragment, null, children),
    useMsal: () => ({
      instance: {
        acquireTokenSilent: async () => ({ accessToken: "test-token" }),
        acquireTokenPopup: async () => ({ accessToken: "test-token" }),
        logout: async () => { },
      },
      accounts: [],
    }),
    useAccount: () => null,
  };
});

// Setup global mocks
beforeAll(() => {
  // Mock ResizeObserver which is not available in jsdom. Mantine's Popover/Menu
  // (via floating-ui) instantiate this with `new`, so the mock must be a real
  // constructable class — an arrow-function implementation throws "is not a
  // constructor".
  class MockResizeObserver {
    observe = vi.fn();
    unobserve = vi.fn();
    disconnect = vi.fn();
  }
  global.ResizeObserver = MockResizeObserver as unknown as typeof ResizeObserver;

  // Mock IntersectionObserver (same constructability requirement)
  class MockIntersectionObserver {
    observe = vi.fn();
    unobserve = vi.fn();
    disconnect = vi.fn();
  }
  global.IntersectionObserver =
    MockIntersectionObserver as unknown as typeof IntersectionObserver;

  // Mock window.matchMedia
  Object.defineProperty(window, "matchMedia", {
    writable: true,
    value: vi.fn().mockImplementation((query) => ({
      matches: false,
      media: query,
      onchange: null,
      addListener: vi.fn(), // deprecated
      removeListener: vi.fn(), // deprecated
      addEventListener: vi.fn(),
      removeEventListener: vi.fn(),
      dispatchEvent: vi.fn(),
    })),
  });

  // Mock crypto for MSAL
  Object.defineProperty(global, "crypto", {
    value: {
      getRandomValues: (arr: Uint8Array) => {
        for (let i = 0; i < arr.length; i++) {
          arr[i] = Math.floor(Math.random() * 256);
        }
        return arr;
      },
      randomUUID: () => "test-uuid",
      subtle: {
        digest: vi.fn().mockResolvedValue(new ArrayBuffer(32)),
        generateKey: vi.fn(),
        exportKey: vi.fn(),
        importKey: vi.fn(),
        sign: vi.fn(),
        verify: vi.fn(),
        encrypt: vi.fn(),
        decrypt: vi.fn(),
        deriveBits: vi.fn(),
        deriveKey: vi.fn(),
        wrapKey: vi.fn(),
        unwrapKey: vi.fn(),
      },
    },
  });

  // Mock TextEncoder/TextDecoder
  global.TextEncoder = TextEncoder;
  global.TextDecoder = TextDecoder;
});
