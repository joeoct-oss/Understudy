/*
  examples.js
  Understudy website

  Created by Yousef Mohamed youseef.elserwey@gmail.com.
  Copyright © 2026 Yousef Mohamed. MIT License.

  The examples index's filter and search: a tool button shows only that tool's cards, and the
  search keeps the cards whose words hold every word typed. Without it every card shows.
*/

function setUpExampleFilter() {
    const cards = [...document.querySelectorAll(".examples-card[data-tool]")];
    const filterButtons = [...document.querySelectorAll("[data-filter]")];
    const searchField = document.querySelector("[data-examples-search]");
    const emptyNote = document.querySelector(".examples-empty");
    if (cards.length === 0 || !searchField) {
        return;
    }
    let chosenTool = "All";

    const showMatchingCards = () => {
        const searchWords = searchField.value.toLowerCase().split(/\s+/).filter(Boolean);
        let shownCount = 0;
        for (const card of cards) {
            const cardWords = card.textContent.toLowerCase();
            const isShown = (chosenTool === "All" || card.dataset.tool === chosenTool)
                && searchWords.every((word) => cardWords.includes(word));
            // A card coming back fades in where it stands; nothing reshuffles.
            if (isShown && card.hidden) {
                card.classList.remove("is-entering");
                void card.offsetWidth;
                card.classList.add("is-entering");
            }
            card.hidden = !isShown;
            shownCount += isShown ? 1 : 0;
        }
        if (emptyNote) {
            emptyNote.hidden = shownCount > 0;
        }
    };

    for (const filterButton of filterButtons) {
        filterButton.addEventListener("click", () => {
            chosenTool = filterButton.dataset.filter;
            for (const otherButton of filterButtons) {
                otherButton.setAttribute("aria-pressed", String(otherButton === filterButton));
            }
            showMatchingCards();
        });
    }
    searchField.addEventListener("input", showMatchingCards);
}

setUpExampleFilter();
