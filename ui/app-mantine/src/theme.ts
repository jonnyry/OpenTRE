import { createTheme, MantineColorsTuple } from "@mantine/core";

// Brand palette: a deliberately non-Azure-blue identity (Fluent/Azure use
// #0078D4 "themePrimary"). Slate for neutrals, teal as the primary accent.
const brand: MantineColorsTuple = [
  "#e6fbf8",
  "#ccf3ee",
  "#99e6dd",
  "#63d8cc",
  "#3bcbbd",
  "#20c0b1",
  "#0eb8a8", // primary shade (index 6, Mantine's default "main" index)
  "#009b8f",
  "#008379",
  "#006b64",
];

const slate: MantineColorsTuple = [
  "#f3f5f7",
  "#e4e8ec",
  "#c8d0d8",
  "#a9b6c2",
  "#8fa0af",
  "#7c90a1",
  "#728799",
  "#5f7285",
  "#516278",
  "#40506a",
];

export const theme = createTheme({
  primaryColor: "brand",
  colors: {
    brand,
    slate,
  },
  primaryShade: 6,
  fontFamily:
    "Inter, -apple-system, BlinkMacSystemFont, 'Segoe UI', Roboto, sans-serif",
  headings: {
    fontWeight: "600",
  },
  defaultRadius: "md",
  shadows: {
    sm: "0 1px 3px 0 rgba(16, 24, 40, 0.08)",
    md: "0 4px 12px 0 rgba(16, 24, 40, 0.10)",
  },
});

// Named brand colors for one-off uses outside the theme object (status
// badges, connect/danger buttons) that previously used Fluent's
// DefaultPalette.green / DefaultPalette.red.
export const statusColors = {
  success: "teal",
  danger: "red",
  warning: "yellow",
  info: "blue",
};
