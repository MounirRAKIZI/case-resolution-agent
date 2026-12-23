import { LightningElement, api, wire } from 'lwc';
import { getRecord } from 'lightning/uiRecordApi';
import { refreshApex } from '@salesforce/apex';
import PRIORITY_FIELD from '@salesforce/schema/Case.Priority';
import STATUS_FIELD from '@salesforce/schema/Case.Status';
import getSlaRisk from '@salesforce/apex/CaseSlaRiskController.getSlaRisk';

import LABEL_CARD_TITLE from '@salesforce/label/c.CaseSlaRisk_CardTitle';
import LABEL_LOADING from '@salesforce/label/c.CaseSlaRisk_Loading';
import LABEL_STATUS_ON_TRACK from '@salesforce/label/c.CaseSlaRisk_StatusOnTrack';
import LABEL_STATUS_AT_RISK from '@salesforce/label/c.CaseSlaRisk_StatusAtRisk';
import LABEL_STATUS_BREACHED from '@salesforce/label/c.CaseSlaRisk_StatusBreached';
import LABEL_STATUS_MET from '@salesforce/label/c.CaseSlaRisk_StatusMet';
import LABEL_TIME_LEFT from '@salesforce/label/c.CaseSlaRisk_TimeLeft';
import LABEL_TIME_OVER from '@salesforce/label/c.CaseSlaRisk_TimeOver';
import LABEL_DURATION_DAYS_HOURS from '@salesforce/label/c.CaseSlaRisk_DurationDaysHours';
import LABEL_DURATION_HOURS_MINUTES from '@salesforce/label/c.CaseSlaRisk_DurationHoursMinutes';
import LABEL_DURATION_MINUTES from '@salesforce/label/c.CaseSlaRisk_DurationMinutes';
import LABEL_CASE_CLOSED from '@salesforce/label/c.CaseSlaRisk_CaseClosed';
import LABEL_DETAIL_OPEN from '@salesforce/label/c.CaseSlaRisk_DetailOpen';
import LABEL_DETAIL_CLOSED from '@salesforce/label/c.CaseSlaRisk_DetailClosed';
import LABEL_NO_SLA_OPEN from '@salesforce/label/c.CaseSlaRisk_NoSlaOpen';
import LABEL_NO_SLA_CLOSED from '@salesforce/label/c.CaseSlaRisk_NoSlaClosed';
import LABEL_OUTCOME_UNAVAILABLE from '@salesforce/label/c.CaseSlaRisk_OutcomeUnavailable';
import LABEL_LOAD_ERROR from '@salesforce/label/c.CaseSlaRisk_LoadError';

const TICK_INTERVAL_MS = 60000;
const MS_PER_MINUTE = 60000;
const MINUTES_PER_HOUR = 60;
const MINUTES_PER_DAY = 1440;

// Status codes. MET and BREACHED (closed cases) come from Apex; ON_TRACK and AT_RISK
// are worked out here because they depend on the current time.
const ON_TRACK = 'ON_TRACK';
const AT_RISK = 'AT_RISK';
const BREACHED = 'BREACHED';
const MET = 'MET';

const LABEL_BY_STATUS = {
    [ON_TRACK]: LABEL_STATUS_ON_TRACK,
    [AT_RISK]: LABEL_STATUS_AT_RISK,
    [BREACHED]: LABEL_STATUS_BREACHED,
    [MET]: LABEL_STATUS_MET
};

const BADGE_CLASS_BY_STATUS = {
    [ON_TRACK]: 'slds-theme_success',
    [AT_RISK]: 'slds-theme_warning',
    [BREACHED]: 'slds-theme_error',
    [MET]: 'slds-theme_success'
};

/** Replaces {0}, {1}, ... in a Custom Label with the given values. */
function format(template, ...values) {
    return template.replace(/\{(\d+)\}/g, (match, index) => values[index] ?? match);
}

/** Formats minutes as the two most significant units, for example "1 d 3 h", "2 h 15 min" or "0 min". */
function formatDuration(totalMinutes) {
    const days = Math.floor(totalMinutes / MINUTES_PER_DAY);
    const hours = Math.floor((totalMinutes % MINUTES_PER_DAY) / MINUTES_PER_HOUR);
    const minutes = totalMinutes % MINUTES_PER_HOUR;
    if (days > 0) {
        return format(LABEL_DURATION_DAYS_HOURS, days, hours);
    }
    if (hours > 0) {
        return format(LABEL_DURATION_HOURS_MINUTES, hours, minutes);
    }
    return format(LABEL_DURATION_MINUTES, minutes);
}

export default class CaseSlaRisk extends LightningElement {
    @api recordId;

    labels = { cardTitle: LABEL_CARD_TITLE, loading: LABEL_LOADING };

    result;
    errorMessage;
    isLoading = true;
    now = Date.now();

    _wiredSla;
    _timerId;
    _lastPriority;
    _lastStatus;
    _hasSeenRecord = false;

    // SLA data from Apex. It does not change with time, so it is cached and only
    // refreshed (see wiredCase) when the case itself changes.
    @wire(getSlaRisk, { caseId: '$recordId' })
    wiredSla(value) {
        this._wiredSla = value;
        const { data, error } = value;
        if (data) {
            this.result = data;
            this.errorMessage = undefined;
            this.isLoading = false;
        } else if (error) {
            this.result = undefined;
            this.errorMessage = error?.body?.message || LABEL_LOAD_ERROR;
            this.isLoading = false;
        }
        this.syncTimer();
    }

    // Priority and Status are the inputs to the SLA. Refresh the Apex data only when
    // one of them changes after the first load.
    @wire(getRecord, { recordId: '$recordId', fields: [PRIORITY_FIELD, STATUS_FIELD] })
    wiredCase({ data }) {
        if (!data) {
            return;
        }
        const priority = data.fields.Priority.value;
        const status = data.fields.Status.value;
        const changed = this._hasSeenRecord && (priority !== this._lastPriority || status !== this._lastStatus);
        this._hasSeenRecord = true;
        this._lastPriority = priority;
        this._lastStatus = status;
        if (changed && this._wiredSla) {
            refreshApex(this._wiredSla);
        }
    }

    connectedCallback() {
        this.now = Date.now();
        this.syncTimer();
    }

    disconnectedCallback() {
        this.stopTimer();
    }

    // The countdown and the live status run in the browser, once a minute, and only
    // while the case is open and has an SLA. Closed cases never start a timer.
    syncTimer() {
        if (this.needsTimer) {
            if (!this._timerId) {
                this.now = Date.now();
                // eslint-disable-next-line @lwc/lwc/no-async-operation
                this._timerId = setInterval(() => {
                    this.now = Date.now();
                }, TICK_INTERVAL_MS);
            }
        } else {
            this.stopTimer();
        }
    }

    stopTimer() {
        if (this._timerId) {
            clearInterval(this._timerId);
            this._timerId = undefined;
        }
    }

    get needsTimer() {
        return !!this.result?.hasSla && !this.result.isClosed;
    }

    // ---- derived state ----

    get hasResult() {
        return !!this.result;
    }

    /** Status code to show, or undefined when there is nothing to show. */
    get statusCode() {
        const r = this.result;
        if (!r?.hasSla) {
            return undefined;
        }
        if (r.isClosed) {
            return r.status || undefined; // MET or BREACHED from Apex
        }
        if (this.now >= Date.parse(r.deadline)) {
            return BREACHED;
        }
        // At risk means MORE than 75% of the SLA time has passed.
        return this.now > Date.parse(r.atRiskDate) ? AT_RISK : ON_TRACK;
    }

    get showStatus() {
        return !!this.statusCode;
    }

    get statusLabel() {
        return LABEL_BY_STATUS[this.statusCode];
    }

    get badgeClass() {
        return BADGE_CLASS_BY_STATUS[this.statusCode] || '';
    }

    get timeText() {
        const r = this.result;
        if (r.isClosed) {
            return LABEL_CASE_CLOSED;
        }
        const msLeft = Date.parse(r.deadline) - this.now;
        // At the deadline the case is Breached, so it counts as "over" from that moment.
        return msLeft <= 0
            ? format(LABEL_TIME_OVER, formatDuration(Math.trunc(-msLeft / MS_PER_MINUTE)))
            : format(LABEL_TIME_LEFT, formatDuration(Math.trunc(msLeft / MS_PER_MINUTE)));
    }

    get detailText() {
        const r = this.result;
        if (r.isClosed) {
            return format(LABEL_DETAIL_CLOSED, r.priority, r.slaHours, r.percentElapsed);
        }
        const created = Date.parse(r.createdDate);
        const slaMs = Date.parse(r.deadline) - created;
        const percent = Math.max(0, Math.floor(((this.now - created) * 100) / slaMs));
        return format(LABEL_DETAIL_OPEN, r.priority, r.slaHours, percent);
    }

    get noStatusText() {
        if (!this.result.hasSla) {
            return this.result.isClosed ? LABEL_NO_SLA_CLOSED : LABEL_NO_SLA_OPEN;
        }
        return LABEL_OUTCOME_UNAVAILABLE;
    }
}
