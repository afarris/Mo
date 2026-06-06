export class Mo {
    constructor() {
        this.currentCMC = '';
        this.hasSelectedCMC = false;
        this.currentCard = null;
        this.cardType = 'creature';
        this.tokenQuery = '';
        this.cardSearchQuery = '';
        this.currentCardSearchCard = null;
        this.init();
    }

    init() {
        this.initWindowFocusTracking();
        this.setupEventListeners();
        this.loadStats();
        this.updateTokenSearchDisplay();
        this.updateCardSearchDisplay();
        this.renderTokenResults([]);
        this.renderCardResults([]);
    }

    initWindowFocusTracking() {
        this.windows = Array.from(document.querySelectorAll('.window'));
        if (!this.windows.length) return;

        this.setActiveWindow(this.windows[0]);

        this.windows.forEach((windowEl) => {
            windowEl.addEventListener('click', () => this.setActiveWindow(windowEl));
            windowEl.addEventListener('focusin', () => this.setActiveWindow(windowEl));
        });

        document.querySelectorAll('.window-row').forEach((windowRow) => {
            windowRow.addEventListener('scrollend', () => {
                const rowWindows = Array.from(windowRow.querySelectorAll('.window'));
                if (!rowWindows.length) return;
                const snapped = rowWindows.reduce((closest, windowEl) => {
                    const dist = Math.abs(windowEl.offsetLeft - windowRow.scrollLeft);
                    return dist < Math.abs(closest.offsetLeft - windowRow.scrollLeft) ? windowEl : closest;
                });
                this.setActiveWindow(snapped);
            });
        });
    }

    setActiveWindow(activeWindow) {
        if (!this.windows || !this.windows.length) return;
        this.windows.forEach((windowEl) => {
            windowEl.classList.toggle('is-active-window', windowEl === activeWindow);
        });
    }

    setupEventListeners() {
        document.addEventListener('keydown', (e) => this.handleKeyboard(e));
        // Tokens + card search are on every page; the rest only wire up when
        // their window is present, so stripped pages (mini.html) don't crash
        // on missing DOM.
        this.setupTokenListeners();
        this.setupCardSearchListeners();
        if (document.querySelector('.momir-window')) this.setupMomirListeners();
        if (document.querySelector('.stonehewer-window')) this.setupStonehewerListeners();
        if (document.querySelector('.jhoira-window')) this.setupJhoiraListeners();
        if (document.querySelector('.decklist-window')) this.setupDecklistListeners();
        if (document.querySelector('.top8-window')) this.setupTop8Listeners();
    }

    handleKeyboard(e) {
        // The number/Enter keys drive the Momir numpad — only active when that
        // window exists.
        if (!document.querySelector('.momir-window')) return;
        if (e.key >= '0' && e.key <= '9') {
            this.appendCMCDigit(e.key);
        }
        if (e.key === 'Backspace' || e.key === 'Delete') this.clear();
        if (e.key === 'Enter') this.getRandomCard();
    }
}
