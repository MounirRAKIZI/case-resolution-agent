import { createElement } from 'lwc';
import { getRecord } from 'lightning/uiRecordApi';
import { refreshApex } from '@salesforce/apex';
import CaseSlaRisk from 'c/caseSlaRisk';
import getSlaRisk from '@salesforce/apex/CaseSlaRiskController.getSlaRisk';

// Custom Labels: real English values, so the tests check the text the user sees.
jest.mock('@salesforce/label/c.CaseSlaRisk_CardTitle', () => ({ default: 'SLA Risk' }), { virtual: true });
jest.mock('@salesforce/label/c.CaseSlaRisk_CaseClosed', () => ({ default: 'Case closed' }), { virtual: true });
jest.mock('@salesforce/label/c.CaseSlaRisk_DetailClosed', () => ({ default: '{0} priority: {1} h SLA, closed at {2}% of the SLA time' }), { virtual: true });
jest.mock('@salesforce/label/c.CaseSlaRisk_DetailOpen', () => ({ default: '{0} priority: {1} h SLA, {2}% elapsed' }), { virtual: true });
jest.mock('@salesforce/label/c.CaseSlaRisk_DurationDaysHours', () => ({ default: '{0} d {1} h' }), { virtual: true });
jest.mock('@salesforce/label/c.CaseSlaRisk_DurationHoursMinutes', () => ({ default: '{0} h {1} min' }), { virtual: true });
jest.mock('@salesforce/label/c.CaseSlaRisk_DurationMinutes', () => ({ default: '{0} min' }), { virtual: true });
jest.mock('@salesforce/label/c.CaseSlaRisk_LoadError', () => ({ default: 'Unable to calculate the SLA status.' }), { virtual: true });
jest.mock('@salesforce/label/c.CaseSlaRisk_Loading', () => ({ default: 'Loading SLA status' }), { virtual: true });
jest.mock('@salesforce/label/c.CaseSlaRisk_NoSlaClosed', () => ({ default: 'No SLA applied to this case.' }), { virtual: true });
jest.mock('@salesforce/label/c.CaseSlaRisk_NoSlaOpen', () => ({ default: 'No SLA applies: set the case priority to High, Medium or Low.' }), { virtual: true });
jest.mock('@salesforce/label/c.CaseSlaRisk_OutcomeUnavailable', () => ({ default: 'The SLA result is unavailable because the case has no closed date.' }), { virtual: true });
jest.mock('@salesforce/label/c.CaseSlaRisk_StatusAtRisk', () => ({ default: 'At risk' }), { virtual: true });
jest.mock('@salesforce/label/c.CaseSlaRisk_StatusBreached', () => ({ default: 'Breached' }), { virtual: true });
jest.mock('@salesforce/label/c.CaseSlaRisk_StatusMet', () => ({ default: 'Met' }), { virtual: true });
jest.mock('@salesforce/label/c.CaseSlaRisk_StatusOnTrack', () => ({ default: 'On track' }), { virtual: true });
jest.mock('@salesforce/label/c.CaseSlaRisk_TimeLeft', () => ({ default: '{0} left' }), { virtual: true });
jest.mock('@salesforce/label/c.CaseSlaRisk_TimeOver', () => ({ default: '{0} over' }), { virtual: true });

jest.mock('@salesforce/apex', () => ({ refreshApex: jest.fn(() => Promise.resolve()) }), { virtual: true });
jest.mock(
    '@salesforce/apex/CaseSlaRiskController.getSlaRisk',
    () => {
        const { createApexTestWireAdapter } = require('@salesforce/sfdx-lwc-jest');
        return { default: createApexTestWireAdapter(jest.fn()) };
    },
    { virtual: true }
);

const HOUR = 3600000;
const CREATED = Date.parse('2026-01-05T08:00:00.000Z');
const at = (hours) => CREATED + hours * HOUR;

// High priority: SLA 4 h, deadline 12:00, At risk after 11:00.
function openCase(overrides = {}) {
    return {
        hasSla: true,
        isClosed: false,
        priority: 'High',
        slaHours: 4,
        createdDate: new Date(CREATED).toISOString(),
        deadline: new Date(at(4)).toISOString(),
        atRiskDate: new Date(at(3)).toISOString(),
        ...overrides
    };
}

function closedCase(status, percentElapsed, overrides = {}) {
    return openCase({ isClosed: true, status, percentElapsed, ...overrides });
}

// Lets pending promise callbacks (wire results, re-renders) run.
function flush() {
    return [1, 2, 3, 4, 5].reduce((chain) => chain.then(() => {}), Promise.resolve());
}

function mount() {
    const element = createElement('c-case-sla-risk', { is: CaseSlaRisk });
    element.recordId = '500000000000001AAA';
    document.body.appendChild(element);
    return element;
}

function emitCase(priority, status) {
    getRecord.emit({ fields: { Priority: { value: priority }, Status: { value: status } } });
}

const badge = (element) => element.shadowRoot.querySelector('lightning-badge');
const text = (element) => element.shadowRoot.textContent;

describe('c-case-sla-risk', () => {
    beforeEach(() => {
        jest.useFakeTimers({ now: at(1) }); // 09:00, 25% of the SLA
        refreshApex.mockClear();
    });

    afterEach(() => {
        while (document.body.firstChild) {
            document.body.removeChild(document.body.firstChild);
        }
        jest.useRealTimers();
    });

    describe('open case, status worked out in the browser', () => {
        it('shows On track with a green badge and the time left', async () => {
            const element = mount();
            getSlaRisk.emit(openCase());
            await flush();

            expect(badge(element).label).toBe('On track');
            expect(badge(element).className).toContain('slds-theme_success');
            expect(text(element)).toContain('3 h 0 min left');
            expect(text(element)).toContain('High priority: 4 h SLA, 25% elapsed');
        });

        it('is still On track at exactly 75%', async () => {
            jest.setSystemTime(at(3));
            const element = mount();
            getSlaRisk.emit(openCase());
            await flush();

            expect(badge(element).label).toBe('On track');
        });

        it('shows At risk with an amber badge after 75%', async () => {
            jest.setSystemTime(at(3) + 1000);
            const element = mount();
            getSlaRisk.emit(openCase());
            await flush();

            expect(badge(element).label).toBe('At risk');
            expect(badge(element).className).toContain('slds-theme_warning');
            expect(text(element)).toContain('59 min left');
        });

        it('shows Breached with a red badge at exactly 100%', async () => {
            jest.setSystemTime(at(4));
            const element = mount();
            getSlaRisk.emit(openCase());
            await flush();

            expect(badge(element).label).toBe('Breached');
            expect(badge(element).className).toContain('slds-theme_error');
            expect(text(element)).toContain('0 min over');
        });

        it('shows the time over once breached', async () => {
            jest.setSystemTime(at(4) + 90 * 60000);
            const element = mount();
            getSlaRisk.emit(openCase());
            await flush();

            expect(text(element)).toContain('1 h 30 min over');
            expect(text(element)).toContain('137% elapsed');
        });

        it('formats days and hours for long SLAs', async () => {
            const element = mount();
            getSlaRisk.emit(
                openCase({
                    priority: 'Low',
                    slaHours: 72,
                    deadline: new Date(at(72)).toISOString(),
                    atRiskDate: new Date(at(54)).toISOString()
                })
            );
            await flush();

            expect(text(element)).toContain('2 d 23 h left');
        });

        it('updates status and countdown every minute without calling the server again', async () => {
            const element = mount();
            getSlaRisk.emit(openCase());
            await flush();
            expect(badge(element).label).toBe('On track');

            jest.advanceTimersByTime(121 * 60000); // 11:01
            await flush();
            expect(badge(element).label).toBe('At risk');
            expect(text(element)).toContain('59 min left');

            jest.advanceTimersByTime(60 * 60000); // 12:01
            await flush();
            expect(badge(element).label).toBe('Breached');
            expect(text(element)).toContain('1 min over');

            expect(refreshApex).not.toHaveBeenCalled();
        });

        it('stops its timer when the component is removed', async () => {
            const element = mount();
            getSlaRisk.emit(openCase());
            await flush();
            expect(jest.getTimerCount()).toBe(1);

            document.body.removeChild(element);
            expect(jest.getTimerCount()).toBe(0);
        });
    });

    describe('closed case', () => {
        it('shows Met with a green badge, and never On track', async () => {
            const element = mount();
            getSlaRisk.emit(closedCase('MET', 50));
            await flush();

            expect(badge(element).label).toBe('Met');
            expect(badge(element).className).toContain('slds-theme_success');
            expect(text(element)).toContain('Case closed');
            expect(text(element)).toContain('closed at 50% of the SLA time');
            expect(text(element)).not.toContain('On track');
        });

        it('shows Breached with a red badge when closed after the deadline', async () => {
            const element = mount();
            getSlaRisk.emit(closedCase('BREACHED', 137));
            await flush();

            expect(badge(element).label).toBe('Breached');
            expect(badge(element).className).toContain('slds-theme_error');
            expect(text(element)).toContain('closed at 137% of the SLA time');
        });

        it('shows the Apex result as it is, whatever the current time', async () => {
            jest.setSystemTime(at(500)); // far past the deadline
            const element = mount();
            getSlaRisk.emit(closedCase('MET', 50));
            await flush();

            expect(badge(element).label).toBe('Met');
            expect(text(element)).toContain('closed at 50%');
        });

        it('does not start a timer, so it never polls or ticks', async () => {
            mount();
            getSlaRisk.emit(closedCase('MET', 50));
            await flush();

            expect(jest.getTimerCount()).toBe(0);
        });

        it('stops the timer when an open case becomes closed', async () => {
            mount();
            getSlaRisk.emit(openCase());
            await flush();
            expect(jest.getTimerCount()).toBe(1);

            getSlaRisk.emit(closedCase('MET', 50));
            await flush();
            expect(jest.getTimerCount()).toBe(0);
        });

        it('explains when the outcome is unavailable (no closed date)', async () => {
            const element = mount();
            getSlaRisk.emit(closedCase(null, null));
            await flush();

            expect(badge(element)).toBeNull();
            expect(text(element)).toContain('no closed date');
        });
    });

    describe('no SLA', () => {
        it('tells the user to set a priority on an open case, with no timer', async () => {
            const element = mount();
            getSlaRisk.emit({ hasSla: false, isClosed: false });
            await flush();

            expect(badge(element)).toBeNull();
            expect(text(element)).toContain('set the case priority');
            expect(jest.getTimerCount()).toBe(0);
        });

        it('says no SLA applied on a closed case', async () => {
            const element = mount();
            getSlaRisk.emit({ hasSla: false, isClosed: true });
            await flush();

            expect(badge(element)).toBeNull();
            expect(text(element)).toContain('No SLA applied to this case.');
        });
    });

    describe('errors', () => {
        it('shows the message returned by Apex', async () => {
            const element = mount();
            getSlaRisk.error({ message: 'The case was not found.' });
            await flush();

            const alert = element.shadowRoot.querySelector('[role="alert"]');
            expect(alert.textContent).toBe('The case was not found.');
        });

        it('falls back to a label when the error has no message', async () => {
            const element = mount();
            getSlaRisk.error({});
            await flush();

            expect(element.shadowRoot.querySelector('[role="alert"]').textContent).toBe(
                'Unable to calculate the SLA status.'
            );
        });
    });

    describe('refreshing the Apex data', () => {
        it('does not refresh on the first load of the record', async () => {
            mount();
            emitCase('High', 'New');
            getSlaRisk.emit(openCase());
            await flush();

            expect(refreshApex).not.toHaveBeenCalled();
        });

        it('refreshes when Priority changes', async () => {
            mount();
            emitCase('High', 'New');
            getSlaRisk.emit(openCase());
            await flush();

            emitCase('Low', 'New');
            await flush();

            expect(refreshApex).toHaveBeenCalledTimes(1);
        });

        it('refreshes when Status changes', async () => {
            mount();
            emitCase('High', 'New');
            getSlaRisk.emit(openCase());
            await flush();

            emitCase('High', 'Closed');
            await flush();

            expect(refreshApex).toHaveBeenCalledTimes(1);
        });

        it('does not refresh when Priority and Status are unchanged', async () => {
            mount();
            emitCase('High', 'New');
            getSlaRisk.emit(openCase());
            await flush();

            emitCase('High', 'New');
            await flush();

            expect(refreshApex).not.toHaveBeenCalled();
        });
    });
});
