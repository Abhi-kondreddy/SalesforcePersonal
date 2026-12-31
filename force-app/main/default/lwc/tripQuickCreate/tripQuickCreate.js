import { LightningElement, api } from 'lwc';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import createBooking from '@salesforce/apex/TripPlannerController.createBooking';
import createPlace from '@salesforce/apex/TripPlannerController.createPlace';
import createMedia from '@salesforce/apex/TripPlannerController.createMedia';
import getSpendTypes from '@salesforce/apex/TripPlannerController.getSpendTypes';

const BUTTONS = {
    booking: 'New booking',
    place: 'Add place',
    media: 'Add media',
    any: 'Add to itinerary'
};

export default class TripQuickCreate extends LightningElement {
    @api recordId;
    @api mode = 'booking';
    @api dayOptions = [];

    open = false;
    saving = false;
    kind = 'booking';
    name = '';
    choice = '';
    second = '';
    cost = '';
    tripDayId = '';
    spendType = '';
    spendTypeOptions = [];

    kindOptions = [
        { label: 'Booking', value: 'booking' },
        { label: 'Place', value: 'place' },
        { label: 'Media', value: 'media' }
    ];
    bookingTypes = ['Flight', 'Hotel', 'Train', 'Car Rental', 'Tour', 'Restaurant'].map((value) => ({
        label: value,
        value
    }));
    priorities = ['Must See', 'Nice to Have', 'If Time'].map((value) => ({ label: value, value }));
    formats = ['Short/Reel', 'Long Video', 'Photo', 'Timelapse', 'Drone'].map((value) => ({ label: value, value }));
    platforms = ['Instagram', 'YouTube', 'TikTok', 'Other'].map((value) => ({ label: value, value }));
    categories = ['Sight', 'Museum', 'Food', 'Nature', 'Shopping', 'Neighborhood', 'Other'].map((value) => ({
        label: value,
        value
    }));

    get buttonLabel() {
        return BUTTONS[this.mode] || BUTTONS.booking;
    }

    get activeKind() {
        return this.mode === 'any' ? this.kind : this.mode;
    }

    get isAny() {
        return this.mode === 'any';
    }

    get isBooking() {
        return this.activeKind === 'booking';
    }

    get isPlace() {
        return this.activeKind === 'place';
    }

    get isMedia() {
        return this.activeKind === 'media';
    }

    get choiceOptions() {
        if (this.isBooking) {
            return this.bookingTypes;
        }
        if (this.isPlace) {
            return this.priorities;
        }
        return this.formats;
    }

    get choiceLabel() {
        if (this.isBooking) {
            return 'Type';
        }
        if (this.isPlace) {
            return 'Priority';
        }
        return 'Format';
    }

    get secondLabel() {
        if (this.isBooking) {
            return 'Confirmation number';
        }
        if (this.isPlace) {
            return 'Category';
        }
        return 'Platform';
    }

    get secondOptions() {
        return this.isPlace ? this.categories : this.platforms;
    }

    get secondIsPicklist() {
        return this.isPlace || this.isMedia;
    }

    get hasDays() {
        return (this.dayOptions || []).length > 1;
    }

    async toggle() {
        this.open = !this.open;
        if (this.open && !this.choice) {
            this.choice = this.choiceOptions[0].value;
            this.second = this.isPlace ? 'Sight' : this.isMedia ? 'Instagram' : '';
        }
        if (this.open && this.recordId) {
            await this.loadSpendTypes();
        }
    }

    async loadSpendTypes() {
        try {
            const rows = await getSpendTypes({ tripId: this.recordId });
            this.spendTypeOptions = (rows || []).map((row) => ({ label: row.Name, value: row.Name }));
            if (!this.spendType && this.spendTypeOptions.length) {
                this.spendType = this.spendTypeOptions[0].value;
            }
        } catch {
            this.spendTypeOptions = [];
        }
    }

    handleSpendType(event) {
        this.spendType = event.detail.value;
    }

    handleName(event) {
        this.name = event.detail.value;
    }
    handleKind(event) {
        this.kind = event.detail.value;
        this.choice = '';
        this.second = '';
    }
    handleChoice(event) {
        this.choice = event.detail.value;
    }
    handleSecond(event) {
        this.second = event.detail.value;
    }
    handleCost(event) {
        this.cost = event.detail.value;
    }
    handleDay(event) {
        this.tripDayId = event.detail.value;
    }

    async save() {
        this.saving = true;
        try {
            const dayId = this.tripDayId || null;
            if (this.isBooking) {
                await createBooking({
                    tripId: this.recordId,
                    bookingName: this.name,
                    bookingType: this.choice,
                    confirmationNumber: this.second,
                    cost: this.cost === '' ? null : Number(this.cost),
                    fromLocation: null,
                    toLocation: null,
                    tripDayId: dayId,
                    spendTypeName: this.spendType
                });
            } else if (this.isPlace) {
                await createPlace({
                    tripId: this.recordId,
                    placeName: this.name,
                    priority: this.choice,
                    category: this.second,
                    tripDayId: dayId
                });
            } else {
                await createMedia({
                    tripId: this.recordId,
                    mediaName: this.name,
                    format: this.choice,
                    platform: this.second,
                    hook: null,
                    tripDayId: dayId
                });
            }
            this.name = '';
            this.cost = '';
            this.open = false;
            this.dispatchEvent(new CustomEvent('created'));
            this.dispatchEvent(
                new ShowToastEvent({ title: 'Saved', message: 'Added to this trip.', variant: 'success' })
            );
        } catch (error) {
            this.dispatchEvent(
                new ShowToastEvent({
                    title: 'Could not save',
                    message: error?.body?.message || 'Check the name and try again.',
                    variant: 'error'
                })
            );
        } finally {
            this.saving = false;
        }
    }
}