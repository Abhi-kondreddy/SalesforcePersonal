import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import { notifyRecordUpdateAvailable } from 'lightning/uiRecordApi';
import { NavigationMixin } from 'lightning/navigation';
import { RefreshEvent } from 'lightning/refresh';
import run from '@salesforce/apex/RecordActionController.run';
import getOptions from '@salesforce/apex/RecordActionController.getOptions';
import RecordActionPicker from 'c/recordActionPicker';

export function messageOf(error) {
    if (!error) {
        return 'Something went wrong.';
    }
    if (Array.isArray(error.body)) {
        return error.body.map((item) => item.message).join(', ');
    }
    return error.body?.message || error.message || 'Something went wrong.';
}

export function toast(cmp, message, variant = 'success') {
    cmp.dispatchEvent(new ShowToastEvent({ title: message, variant }));
}

export function openRecord(cmp, recordId) {
    cmp[NavigationMixin.Navigate]({
        type: 'standard__recordPage',
        attributes: { recordId, actionName: 'view' }
    });
}

export async function refresh(recordId, cmp) {
    try {
        await notifyRecordUpdateAvailable([{ recordId }]);
    } catch {
        // The page reloads its data on the next visit even when the refresh signal fails.
    }
    cmp?.dispatchEvent(new RefreshEvent());
}

export async function runAction(cmp, action, value) {
    try {
        const result = await run({ recordId: cmp.recordId, action, value });
        await refresh(cmp.recordId, cmp);
        if (result?.message) {
            toast(cmp, result.message);
        }
        if (result?.openUrl) {
            window.open(result.openUrl, '_blank', 'noopener');
        }
        if (result?.openRecordId) {
            openRecord(cmp, result.openRecordId);
        }
        return result;
    } catch (error) {
        toast(cmp, messageOf(error), 'error');
        return null;
    }
}

export async function pickAndRun(cmp, action, settings) {
    const { label, confirmLabel, emptyMessage, options } = settings;
    let choices = options;
    if (!choices) {
        try {
            choices = await getOptions({ recordId: cmp.recordId, kind: action });
        } catch (error) {
            toast(cmp, messageOf(error), 'error');
            return null;
        }
    }
    if (!choices || choices.length === 0) {
        toast(cmp, emptyMessage || 'Nothing to choose from.', 'info');
        return null;
    }
    const picked = await RecordActionPicker.open({
        size: 'small',
        label,
        confirmLabel,
        options: choices
    });
    if (!picked) {
        return null;
    }
    return runAction(cmp, action, picked.value);
}