import React from "react";
import { describe, it, expect } from "vitest";
import { render, screen } from "../../test-utils";
import { PowerStateBadge } from "./PowerStateBadge";
import { VMPowerStates } from "../../models/resource";

describe("PowerStateBadge Component", () => {
    it("renders running state with a teal indicator dot", () => {
        const { container } = render(<PowerStateBadge state={VMPowerStates.Running} />);

        const badge = screen.getByText("running");
        expect(badge).toBeInTheDocument();

        const indicator = container.querySelector("span[style*='border-radius']");
        expect(indicator).toBeInTheDocument();
        expect(indicator).toHaveStyle({ backgroundColor: "var(--mantine-color-teal-7)" });
    });

    it("renders stopped state with a red indicator dot", () => {
        const { container } = render(<PowerStateBadge state={VMPowerStates.Stopped} />);

        const badge = screen.getByText("stopped");
        expect(badge).toBeInTheDocument();

        const indicator = container.querySelector("span[style*='border-radius']");
        expect(indicator).toBeInTheDocument();
        expect(indicator).toHaveStyle({ backgroundColor: "var(--mantine-color-red-7)" });
    });

    it("renders starting state with a red (non-running) indicator dot", () => {
        const { container } = render(<PowerStateBadge state={VMPowerStates.Starting} />);

        const badge = screen.getByText("starting");
        expect(badge).toBeInTheDocument();

        const indicator = container.querySelector("span[style*='border-radius']");
        expect(indicator).toHaveStyle({ backgroundColor: "var(--mantine-color-red-7)" });
    });

    it("renders stopping state with a red (non-running) indicator dot", () => {
        const { container } = render(<PowerStateBadge state={VMPowerStates.Stopping} />);

        const badge = screen.getByText("stopping");
        expect(badge).toBeInTheDocument();

        const indicator = container.querySelector("span[style*='border-radius']");
        expect(indicator).toHaveStyle({ backgroundColor: "var(--mantine-color-red-7)" });
    });

    it("renders deallocating state with a red (non-running) indicator dot", () => {
        const { container } = render(<PowerStateBadge state={VMPowerStates.Deallocating} />);

        const badge = screen.getByText("deallocating");
        expect(badge).toBeInTheDocument();

        const indicator = container.querySelector("span[style*='border-radius']");
        expect(indicator).toHaveStyle({ backgroundColor: "var(--mantine-color-red-7)" });
    });

    it("renders deallocated state with a red (non-running) indicator dot", () => {
        const { container } = render(<PowerStateBadge state={VMPowerStates.Deallocated} />);

        const badge = screen.getByText("deallocated");
        expect(badge).toBeInTheDocument();

        const indicator = container.querySelector("span[style*='border-radius']");
        expect(indicator).toHaveStyle({ backgroundColor: "var(--mantine-color-red-7)" });
    });

    it("strips 'VM ' prefix from state text", () => {
        render(<PowerStateBadge state={VMPowerStates.Running} />);

        // Should show "running" not "VM running"
        expect(screen.getByText("running")).toBeInTheDocument();
        expect(screen.queryByText("VM running")).not.toBeInTheDocument();
    });

    it("renders nothing when state is undefined", () => {
        render(<PowerStateBadge state={undefined as unknown as VMPowerStates} />);

        expect(screen.queryByText(/.+/)).not.toBeInTheDocument();
    });

    it("renders nothing when state is null", () => {
        render(<PowerStateBadge state={null as unknown as VMPowerStates} />);

        expect(screen.queryByText(/.+/)).not.toBeInTheDocument();
    });

    it("renders nothing when state is empty string", () => {
        render(<PowerStateBadge state={"" as unknown as VMPowerStates} />);

        expect(screen.queryByText(/.+/)).not.toBeInTheDocument();
    });
});
