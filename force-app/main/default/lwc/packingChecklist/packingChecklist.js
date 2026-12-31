import { LightningElement, api, wire } from 'lwc';
import { refreshApex } from '@salesforce/apex';
import { RefreshEvent, registerRefreshHandler, unregisterRefreshHandler } from 'lightning/refresh';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import getPackingBoard from '@salesforce/apex/TripPlannerController.getPackingBoard';
import addPackingLists from '@salesforce/apex/TripPlannerController.addPackingLists';
import addPackingItem from '@salesforce/apex/TripPlannerController.addPackingItem';
import setPacked from '@salesforce/apex/TripPlannerController.setPacked';

export default class PackingChecklist extends LightningElement {
    @api recordId;
    board;
    errorMessage;
    selectedListIds = [];
    itemName = '';
    category = 'Clothes';
    wiredResult;

    categoryOptions = ['Clothes', 'Toiletries', 'Electronics', 'Documents', 'Medicines', 'Gear', 'Misc'].map((value) => ({
        label: value,
        value
    }));

    connectedCallback() {
        this.refreshHandlerId = registerRefreshHandler(this, this.reloadFromPage);
    }

    disconnectedCallback() {
        unregisterRefreshHandler(this.refreshHandlerId);
    }

    reloadFromPage() {
        return this.wiredResult ? refreshApex(this.wiredResult) : Promise.resolve();
    }

    @wire(getPackingBoard, { tripId: '$recordId' })
    wiredBoard(result) {
        this.wiredResult = result;
        const { data, error } = result;
        if (data) {
            this.board = data;
            this.errorMessage = undefined;
        } else if (error) {
            this.errorMessage = error?.body?.message || 'Unable to load the packing list.';
        }
    }

    get listOptions() {
        return (this.board?.packingLists || []).map((list) => {
            const count = list.Item_Count__c || 0;
            return { label: `${list.Name} (${count} item${count === 1 ? '' : 's'})`, value: list.Id };
        });
    }

    get hasLists() {
        return this.listOptions.length > 0;
    }

    get addListsDisabled() {
        return this.selectedListIds.length === 0;
    }

    get groups() {
        const buckets = new Map();
        (this.board?.items || []).forEach((item) => {
            const key = item.Category__c || 'Misc';
            if (!buckets.has(key)) {
                buckets.set(key, []);
            }
            buckets.get(key).push(item);
        });
        return Array.from(buckets, ([label, items]) => ({ label, items }));
    }

    get progress() {
        const items = this.board?.items || [];
        const packed = items.filter((item) => item.Is_Packed__c).length;
        return `${packed} / ${items.length} packed`;
    }

    handleLists(event) {
        this.selectedListIds = event.detail.value;
    }
    handleName(event) {
        this.itemName = event.detail.value;
    }
    handleCategory(event) {
        this.category = event.detail.value;
    }

    async addLists() {
        try {
            const added = await addPackingLists({ packingListIds: this.selectedListIds, tripId: this.recordId });
            const message =
                added === 0 ? 'Everything on those lists is already on this trip.' : `${added} new item${added === 1 ? '' : 's'} added.`;
            this.toast('Packing lists added', message, 'success');
            this.selectedListIds = [];
            await refreshApex(this.wiredResult);
            this.dispatchEvent(new RefreshEvent());
        } catch (error) {
            this.toast('Could not add the lists', error?.body?.message || 'Try again.', 'error');
        }
    }

    async addItem() {
        try {
            await addPackingItem({
                tripId: this.recordId,
                itemName: this.itemName,
                category: this.category,
                quantity: 1
            });
            this.itemName = '';
            await refreshApex(this.wiredResult);
            this.dispatchEvent(new RefreshEvent());
        } catch (error) {
            this.toast('Could not add the item', error?.body?.message || 'Enter a name.', 'error');
        }
    }

    async togglePacked(event) {
        try {
            await setPacked({ itemId: event.target.dataset.id, packed: event.target.checked });
            await refreshApex(this.wiredResult);
            this.dispatchEvent(new RefreshEvent());
        } catch (error) {
            this.toast('Could not update the item', error?.body?.message || 'Try again.', 'error');
        }
    }

    toast(title, message, variant) {
        this.dispatchEvent(new ShowToastEvent({ title, message, variant }));
    }
}