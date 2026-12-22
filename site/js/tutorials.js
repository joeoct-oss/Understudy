/*
  tutorials.js
  Understudy website

  Created by Yousef Mohamed youseef.elserwey@gmail.com.
  Copyright © 2026 Yousef Mohamed. MIT License.

  The tutorial steps page: it marks the step crossing the middle of the screen as the current one,
  fills the bar and the code panel for it, and opens a file whole over the page. An
  IntersectionObserver picks the step, so nothing runs while the page scrolls. The panel comes with
  the first step's code; each step's waits in a <template> until its step is current. Without the script, each step shows its
  own snippet and Whole file opens the file on GitHub.
*/

const tutorialReducedMotion = window.matchMedia("(prefers-reduced-motion: reduce)");
// The code panel sits beside the steps from here up; css/tutorials.css has the same step.
const tutorialWideScreen = window.matchMedia("(width >= 56.25em)");
const tutorialCopiedMilliseconds = 1500;

function setUpTutorial() {
    const layout = document.querySelector("[data-tutorial]");
    if (!layout) {
        return;
    }
    const steps = [...layout.querySelectorAll(".tutorial-step")];
    const sectionLinks = [...document.querySelectorAll("[data-section-link]")];
    const position = document.querySelector("[data-step-position]");
    const progress = document.querySelector("[data-progress]");
    const panel = layout.querySelector("[data-panel]");
    const panelCode = panel.querySelector("[data-panel-code]");
    // The page comes with the first step's code in the panel.
    let shownStep = steps[0];
    let swapTimer = 0;

    function fillPanel(step) {
        const template = document.getElementById(`step-${step.dataset.step}-code`);
        panelCode.replaceChildren(template.content.cloneNode(true));
        panel.querySelector("[data-panel-file]").textContent = step.dataset.fileName;
        panel.querySelector("[data-panel-change]").textContent = step.dataset.change;
        const link = panel.querySelector("[data-panel-link]");
        const stepLink = step.querySelector(".tutorial-whole-file");
        link.href = stepLink.href;
        link.dataset.file = step.dataset.file;
        link.dataset.stepLink = step.dataset.step;
    }

    // The panel crossfades to the new step's code: out, swap, back in, opacity only.
    function showInPanel(step) {
        if (shownStep === step || !tutorialWideScreen.matches) {
            return;
        }
        shownStep = step;
        window.clearTimeout(swapTimer);
        if (tutorialReducedMotion.matches || panelCode.childElementCount === 0) {
            fillPanel(step);
            return;
        }
        panelCode.classList.add("is-changing");
        swapTimer = window.setTimeout(() => {
            fillPanel(step);
            panelCode.classList.remove("is-changing");
        }, 120);
    }

    function makeCurrent(currentStep) {
        const number = Number(currentStep.dataset.step);
        for (const step of steps) {
            const stepNumber = Number(step.dataset.step);
            step.classList.toggle("is-current", stepNumber === number);
            step.classList.toggle("is-done", stepNumber < number);
        }
        const section = currentStep.dataset.section;
        for (const link of sectionLinks) {
            if (link.dataset.sectionLink === section) {
                link.setAttribute("aria-current", "location");
            } else {
                link.removeAttribute("aria-current");
            }
        }
        const stepText = `Step ${number} of ${steps.length}`;
        position.textContent = tutorialWideScreen.matches ? stepText : `Section ${section} · ${stepText}`;
        progress.style.transform = `scaleX(${number / steps.length})`;
        showInPanel(currentStep);
    }

    layout.classList.add("is-tracking");
    let currentStep = steps[0];
    makeCurrent(currentStep);
    // The middle line of the screen: a step is current while it crosses it.
    const observer = new IntersectionObserver(
        (entries) => {
            for (const entry of entries) {
                if (entry.isIntersecting) {
                    currentStep = entry.target;
                    makeCurrent(currentStep);
                }
            }
        },
        { rootMargin: "-50% 0px -50% 0px" },
    );
    for (const step of steps) {
        observer.observe(step);
    }

    function useWidth() {
        shownStep = null;
        makeCurrent(currentStep);
    }
    tutorialWideScreen.addEventListener("change", useWidth);

    setUpPanelCopy(panel);
    setUpFileView();
}

// Copies the panel's file as the panel starts it: without the licence header.
function setUpPanelCopy(panel) {
    const copyButton = panel.querySelector("[data-panel-copy]");
    const label = copyButton.querySelector(".us-copy-label");
    let resetTimer = 0;
    copyButton.addEventListener("click", async () => {
        const link = panel.querySelector("[data-panel-link]");
        const template = document.getElementById(`file-${link.dataset.file}`);
        if (!template || !navigator.clipboard) {
            return;
        }
        // The header's lines, after the tools version a Package.swift keeps above it.
        const headerStart = Number(template.dataset.headerStart);
        const headerEnd = Number(template.dataset.headerEnd);
        const lines = [...template.content.querySelectorAll(".tutorial-line")]
            .filter((line, index) => index < headerStart || index >= headerEnd)
            .map((line) => line.textContent);
        try {
            await navigator.clipboard.writeText(lines.join("\n"));
        } catch {
            return;
        }
        copyButton.classList.add("is-copied");
        label.textContent = "Copied";
        window.clearTimeout(resetTimer);
        resetTimer = window.setTimeout(() => {
            copyButton.classList.remove("is-copied");
            label.textContent = "";
        }, tutorialCopiedMilliseconds);
    });
}

// Whole file opens over the page at ?file=<name>, so Back closes it and returns to the same
// step, and the address opens it again.
function setUpFileView() {
    const fileView = document.querySelector("[data-file-view]");
    if (!fileView || typeof fileView.showModal !== "function") {
        return;
    }
    const fileName = fileView.querySelector("[data-file-view-name]");
    const fileCode = fileView.querySelector("[data-file-view-code]");
    let openedHere = false;

    function open(fileKey) {
        const template = document.getElementById(`file-${fileKey}`);
        if (!template) {
            return false;
        }
        fileName.textContent = template.dataset.fileName;
        fileCode.replaceChildren(template.content.cloneNode(true));
        if (!fileView.open) {
            fileView.showModal();
        }
        return true;
    }

    document.addEventListener("click", (event) => {
        const link = event.target.closest(".tutorial-whole-file");
        if (!link || event.button !== 0 || event.metaKey || event.ctrlKey || event.shiftKey) {
            return;
        }
        if (open(link.dataset.file)) {
            event.preventDefault();
            const address = new URL(window.location.href);
            address.searchParams.set("file", link.dataset.file);
            address.hash = `step-${link.dataset.stepLink}`;
            window.history.pushState({ file: link.dataset.file }, "", address);
            openedHere = true;
        }
    });

    fileView.querySelector("[data-file-view-close]").addEventListener("click", () => fileView.close());
    // Escape and Close both close the view; the address goes back to the page's own.
    fileView.addEventListener("close", () => {
        fileCode.replaceChildren();
        if (new URL(window.location.href).searchParams.has("file")) {
            if (openedHere) {
                openedHere = false;
                window.history.back();
            } else {
                const address = new URL(window.location.href);
                address.searchParams.delete("file");
                window.history.replaceState(null, "", address);
            }
        }
    });
    window.addEventListener("popstate", () => {
        const fileKey = new URL(window.location.href).searchParams.get("file");
        if (fileKey) {
            open(fileKey);
        } else if (fileView.open) {
            openedHere = false;
            fileView.close();
        }
    });

    const startingFile = new URL(window.location.href).searchParams.get("file");
    if (startingFile) {
        open(startingFile);
    }
}

setUpTutorial();
