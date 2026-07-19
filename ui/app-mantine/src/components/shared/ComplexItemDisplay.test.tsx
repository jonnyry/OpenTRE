import React from "react";
import { describe, it, expect } from "vitest";
import { render, screen, fireEvent, waitFor } from "../../test-utils";
import { ComplexPropertyModal } from "./ComplexItemDisplay";

// Mantine's Modal mounts its content one effect tick behind the `opened`
// prop (its Transition component settles asynchronously even with test
// timings), so callers must await the dialog appearing rather than asserting
// immediately after the click that opens it.
const openModal = async () => {
  fireEvent.click(screen.getByText("[details]"));
  return screen.findByRole("dialog");
};

describe("ComplexPropertyModal Component", () => {
  const mockComplexData = {
    stringProperty: "test string",
    numberProperty: 42,
    nestedObject: {
      innerString: "inner value",
      innerNumber: 123,
      deepNested: {
        deepProperty: "deep value",
      },
    },
    arrayProperty: ["item1", "item2", "item3"],
  };

  it("renders the details link", () => {
    render(<ComplexPropertyModal val={mockComplexData} title="Test Modal" />);

    expect(screen.getByText("[details]")).toBeInTheDocument();
  });

  it("opens modal when details link is clicked", async () => {
    render(<ComplexPropertyModal val={mockComplexData} title="Test Modal" />);

    // Modal should not be visible initially
    expect(screen.queryByRole("dialog")).not.toBeInTheDocument();

    // Click the details link and wait for the modal to open
    await openModal();

    expect(screen.getByRole("dialog")).toBeInTheDocument();
    expect(screen.getByText("Test Modal")).toBeInTheDocument();
  });

  it("closes modal when close button is clicked", async () => {
    render(<ComplexPropertyModal val={mockComplexData} title="Test Modal" />);

    // Open the modal
    await openModal();

    // Click close button
    const closeButton = screen.getByLabelText("Close popup modal");
    fireEvent.click(closeButton);

    // Modal should be closed (exit transition unmounts it asynchronously)
    await waitFor(() => {
      expect(screen.queryByRole("dialog")).not.toBeInTheDocument();
    });
  });

  it("displays simple properties in the modal", async () => {
    render(<ComplexPropertyModal val={mockComplexData} title="Test Modal" />);

    // Open the modal
    await openModal();

    // Check that simple properties are displayed
    expect(screen.getByText(/stringProperty:/)).toBeInTheDocument();
    expect(screen.getByText(/test string/)).toBeInTheDocument();
    expect(screen.getByText(/numberProperty:/)).toBeInTheDocument();
    expect(screen.getByText(/42/)).toBeInTheDocument();
  });

  it("displays nested objects with expand/collapse functionality", async () => {
    render(<ComplexPropertyModal val={mockComplexData} title="Test Modal" />);

    // Open the modal
    await openModal();

    // Check that nested object label is displayed
    expect(screen.getByText("nestedObject:")).toBeInTheDocument();

    // Find expand/collapse buttons for nested objects (nestedObject + arrayProperty),
    // excluding the modal's own close button.
    const toggleButtons = screen
      .getAllByRole("button")
      .filter((button) => button.getAttribute("aria-label") !== "Close popup modal");

    expect(toggleButtons.length).toBe(2);
  });

  it("expands and collapses nested objects when chevron is clicked", async () => {
    render(<ComplexPropertyModal val={mockComplexData} title="Test Modal" />);

    // Open the modal
    await openModal();

    const getToggleButtons = () =>
      screen
        .getAllByRole("button")
        .filter((button) => button.getAttribute("aria-label") !== "Close popup modal");

    // The nested object's contents are not shown until expanded
    expect(screen.queryByText(/innerString:/)).not.toBeInTheDocument();

    // First toggle button corresponds to nestedObject
    fireEvent.click(getToggleButtons()[0]);

    // Should now show the nested object's inner properties
    expect(screen.getByText(/innerString:/)).toBeInTheDocument();

    // Click again to collapse
    fireEvent.click(getToggleButtons()[0]);

    expect(screen.queryByText(/innerString:/)).not.toBeInTheDocument();
  });

  it("handles array data correctly", async () => {
    const arrayData = ["first", "second", "third"];
    render(<ComplexPropertyModal val={arrayData} title="Array Modal" />);

    // Open the modal
    await openModal();

    // Array items should be displayed without keys
    expect(screen.getByText("first")).toBeInTheDocument();
    expect(screen.getByText("second")).toBeInTheDocument();
    expect(screen.getByText("third")).toBeInTheDocument();
  });

  it("handles simple string data", async () => {
    const simpleData = "Simple string value";
    render(<ComplexPropertyModal val={simpleData} title="String Modal" />);

    // Open the modal
    await openModal();

    // Simple string should be displayed (note: strings are treated as arrays in the component)
    // So we expect individual characters to be displayed
    expect(screen.getAllByText("S")).toHaveLength(1);
    expect(screen.getAllByText("i")).toHaveLength(2); // "i" appears twice in "Simple string value"
    expect(screen.getByText("m")).toBeInTheDocument();
  });

  it("handles empty object", async () => {
    const emptyData = {};
    render(<ComplexPropertyModal val={emptyData} title="Empty Modal" />);

    // Open the modal
    await openModal();

    // Modal should open without errors
    expect(screen.getByRole("dialog")).toBeInTheDocument();
    expect(screen.getByText("Empty Modal")).toBeInTheDocument();
  });

  it("displays deeply nested structures", async () => {
    const deepData = {
      level1: {
        level2: {
          level3: {
            deepValue: "found it!",
          },
        },
      },
    };

    render(<ComplexPropertyModal val={deepData} title="Deep Modal" />);

    // Open the modal
    await openModal();

    // Should show the first level
    expect(screen.getByText("level1:")).toBeInTheDocument();
  });

  it("properly handles numeric keys in arrays", async () => {
    const numericKeyData = {
      0: "zero",
      1: "one",
      2: "two",
      regularKey: "regular value"
    };

    render(<ComplexPropertyModal val={numericKeyData} title="Numeric Keys Modal" />);

    // Open the modal
    await openModal();

    // Regular key should show with colon
    expect(screen.getByText(/regularKey:/)).toBeInTheDocument();
    expect(screen.getByText(/regular value/)).toBeInTheDocument();

    // Numeric keys (array-like) should not show colon
    expect(screen.getByText("zero")).toBeInTheDocument();
    expect(screen.getByText("one")).toBeInTheDocument();
    expect(screen.getByText("two")).toBeInTheDocument();
  });
});
