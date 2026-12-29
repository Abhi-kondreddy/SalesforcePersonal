import { LightningElement } from 'lwc';
import { NavigationMixin } from 'lightning/navigation';
import getDashboard from '@salesforce/apex/SocialDashboardController.getDashboard';

const PLATFORM_ICONS = {
    YouTube: 'standard:video',
    Instagram: 'standard:photo',
    TikTok: 'standard:video',
    LinkedIn: 'standard:social',
    X: 'standard:social'
};
const PLATFORM_COLORS = {
    YouTube: '#c23934',
    Instagram: '#c13584',
    TikTok: '#181818',
    LinkedIn: '#0a66c2',
    X: '#181818'
};
const FOLLOWER_NOUN = { YouTube: 'Subscribers' };
const STALE_POST_DAYS = 7;
const CHART_WIDTH = 300;
const CHART_HEIGHT = 110;
const CHART_PAD = 8;
const DATE_FORMAT = new Intl.DateTimeFormat(undefined, { month: 'short', day: 'numeric' });
const DATE_TIME_FORMAT = new Intl.DateTimeFormat(undefined, { month: 'short', day: 'numeric', hour: 'numeric', minute: '2-digit' });

export default class SocialDashboard extends NavigationMixin(LightningElement) {
    dashboard;
    errorMessage;
    isLoading = true;
    selectedId;
    channel;

    connectedCallback() {
        this.load();
    }

    async load() {
        this.isLoading = true;
        this.errorMessage = undefined;
        try {
            this.dashboard = await getDashboard();
            const ids = (this.dashboard.channels || []).map((c) => c.recordId);
            this.selectChannel(ids.includes(this.selectedId) ? this.selectedId : ids[0]);
        } catch (error) {
            this.errorMessage = error?.body?.message || error?.message || 'Unable to load the dashboard.';
        } finally {
            this.isLoading = false;
        }
    }

    get hasChannels() {
        return (this.dashboard?.channels || []).length > 0;
    }

    get showEmpty() {
        return this.dashboard && !this.hasChannels;
    }

    get totals() {
        const d = this.dashboard || {};
        return [
            { key: 'followers', label: 'Followers', value: whole(d.followers) },
            { key: 'views', label: 'Total views', value: whole(d.totalViews) },
            { key: 'live', label: 'Live posts', value: whole(d.livePosts) },
            { key: 'last30', label: 'Posted, last 30 days', value: whole(d.postsLast30) },
            { key: 'engagement', label: 'Engagement rate', value: pct(d.engagementRate) },
            { key: 'waiting', label: 'Waiting for reply', value: whole(d.waitingComments) }
        ];
    }

    get showChannelPicker() {
        return (this.dashboard?.channels || []).length > 1;
    }

    get channelOptions() {
        return (this.dashboard?.channels || []).map((c) => ({
            id: c.recordId,
            label: `${c.platform} · ${c.name}`,
            className: c.recordId === this.selectedId ? 'chip chip_active' : 'chip'
        }));
    }

    handleSelectChannel(event) {
        this.selectChannel(event.currentTarget.dataset.id);
    }

    selectChannel(recordId) {
        this.selectedId = recordId;
        const raw = (this.dashboard?.channels || []).find((c) => c.recordId === recordId);
        this.channel = raw ? buildChannel(raw) : undefined;
    }

    openPage(event) {
        this[NavigationMixin.Navigate]({ type: 'standard__navItemPage', attributes: { apiName: event.currentTarget.dataset.page } });
    }

    openRecord(event) {
        event.preventDefault();
        this[NavigationMixin.Navigate]({
            type: 'standard__recordPage',
            attributes: { recordId: event.currentTarget.dataset.id, actionName: 'view' }
        });
    }
}

function buildChannel(c) {
    const followerNoun = FOLLOWER_NOUN[c.platform] || 'Followers';
    const accent = PLATFORM_COLORS[c.platform] || '#0b5cab';
    const trend = c.trend || [];
    const postingGoal = Number(c.postingGoal || 0);
    const metrics = (c.metrics || []).map((m) => ({ ...m, display: formatMetric(m.value, m.format) }));
    const byType = c.byType || [];
    const maxTypeViews = Math.max(1, ...byType.map((t) => Number(t.avgViews || 0)));
    const checkpoints = c.checkpoints || [];
    const maxCheckpoint = Math.max(1, ...checkpoints.map((p) => Number(p.avgViews || 0)));

    return {
        ...c,
        iconName: PLATFORM_ICONS[c.platform] || 'standard:social',
        headerStyle: `border-top: 4px solid ${accent}`,
        handleLabel: c.handle ? (c.handle.startsWith('@') ? c.handle : `@${c.handle}`) : c.name,
        syncLabel: c.isManual ? 'Logged by hand' : `${c.lastSyncStatus || 'Not synced'}${c.lastSynced ? ` · ${DATE_TIME_FORMAT.format(new Date(c.lastSynced))}` : ''}`,
        syncClass: !c.isManual && c.lastSyncStatus && c.lastSyncStatus !== 'Success' ? 'sync sync_warn' : 'sync',
        kpis: [
            kpi('followers', followerNoun, whole(c.followers), growthText(c.followersDelta7, c.followersDelta30, c)),
            kpi('views', 'Total views', whole(c.totalViews), growthText(c.viewsDelta7, c.viewsDelta30, c)),
            kpi('posts', 'Live posts', whole(c.livePosts), c.absentPosts ? `${c.absentPosts} removed or private` : `${whole(c.postsLast30)} in the last 30 days`),
            kpi('engagement', 'Engagement rate', pct(c.engagementRate), `${whole(c.likes)} likes · ${whole(c.comments)} comments`),
            kpi(
                'lastPost',
                'Last post',
                c.daysSinceLastPost == null ? '—' : c.daysSinceLastPost === 0 ? 'Today' : `${c.daysSinceLastPost}d ago`,
                c.avgDaysBetweenPosts == null ? 'Not enough posts for a cadence' : `Posting every ${c.avgDaysBetweenPosts} days on average`,
                c.daysSinceLastPost != null && c.daysSinceLastPost > STALE_POST_DAYS
            )
        ],
        metricsTitle: `${c.platform || 'Channel'} metrics`,
        hasMetrics: metrics.length > 0,
        metrics,
        trackingNote: c.historyStart ? `Tracking since ${formatDate(c.historyStart)} (${c.historyDays} days of history)` : 'No daily history yet. It starts with the next sync or manual log.',
        followersChart: lineChart(trend.map((p) => ({ date: p.snapshotDate, value: p.followers })), whole),
        viewsChart: columnChart(trend.slice(-30).map((p) => ({ date: p.snapshotDate, value: p.viewsDelta })), accent),
        followerNoun,
        hasCheckpoints: checkpoints.length > 0,
        checkpoints: checkpoints.map((p) => ({
            key: p.label,
            label: p.label,
            value: whole(p.avgViews),
            note: `${p.posts} ${p.posts === 1 ? 'post' : 'posts'}`,
            style: `width:${(Number(p.avgViews || 0) / maxCheckpoint) * 100}%;background:${accent}`
        })),
        hasTypes: byType.length > 0,
        byType: byType.map((t) => ({
            key: t.label,
            label: t.label,
            posts: `${t.posts} ${t.posts === 1 ? 'post' : 'posts'}`,
            avgViews: `${whole(t.avgViews)} avg views`,
            engagement: pct(t.engagementRate),
            style: `width:${(Number(t.avgViews || 0) / maxTypeViews) * 100}%;background:${accent}`
        })),
        highlights: [highlight('best', 'Most viewed', c.bestPost, (p) => `${whole(p.views)} views`), highlight('engaging', 'Most engaging', c.mostEngagingPost, (p) => `${pct(p.engagementRate)} engagement`)].filter(Boolean),
        hasRecentPosts: (c.recentPosts || []).length > 0,
        recentPosts: (c.recentPosts || []).map((p) => ({
            ...p,
            dateLabel: p.publishedAt ? formatDate(p.publishedAt) : '—',
            viewsLabel: whole(p.views),
            likesLabel: whole(p.likes),
            commentsLabel: whole(p.comments),
            engagementLabel: pct(p.engagementRate),
            perDayLabel: p.viewsPerDay == null ? '—' : decimal(p.viewsPerDay, 1)
        })),
        goals: [
            c.followersGoal ? goal('followers', `${followerNoun} goal`, `${whole(c.followers)} of ${whole(c.followersGoal)}`, c.goalPercent) : null,
            postingGoal > 0 ? goal('posting', 'Posts this week', `${c.postsThisWeek} of ${postingGoal}`, Math.min(100, Math.round((c.postsThisWeek / postingGoal) * 100))) : null,
            c.nextMilestone
                ? goal('milestone', `Next milestone: ${c.nextMilestone.name}`, `${whole(c.nextMilestone.current)} of ${whole(c.nextMilestone.target)} ${String(c.nextMilestone.metric || '').toLowerCase()}`, c.nextMilestone.percent || 0)
                : null
        ].filter(Boolean),
        commentsLabel: `${whole(c.waitingComments)} waiting for a reply · ${whole(c.unreadComments)} unread`
    };
}

function kpi(key, label, value, note, warn) {
    return { key, label, value, note, className: warn ? 'kpi kpi_warn' : 'kpi' };
}

function goal(key, label, detail, percent) {
    return { key, label, detail, percent: percent || 0, barStyle: `width:${percent || 0}%` };
}

function highlight(key, label, post, metric) {
    if (!post) {
        return null;
    }
    return { key, label, recordId: post.recordId, title: post.title, metric: metric(post), meta: `${post.contentType || 'Post'} · ${post.publishedAt ? formatDate(post.publishedAt) : 'No date'}` };
}

function growthText(delta7, delta30, c) {
    if (delta7 == null && delta30 == null) {
        return 'No history yet';
    }
    const days = c.historyDays || 0;
    if (days < 7) {
        return `${signed(delta7)} since ${formatDate(c.historyStart)}`;
    }
    if (days < 30) {
        return `${signed(delta7)} in 7 days · ${signed(delta30)} since ${formatDate(c.historyStart)}`;
    }
    return `${signed(delta7)} in 7 days · ${signed(delta30)} in 30 days`;
}

function lineChart(points, format) {
    const series = points.filter((p) => p.value !== null && p.value !== undefined);
    if (series.length < 2) {
        return { hasChart: false };
    }
    const values = series.map((p) => Number(p.value));
    const min = Math.min(...values);
    const max = Math.max(...values);
    const range = max - min;
    const step = (CHART_WIDTH - CHART_PAD * 2) / (series.length - 1);
    const coords = series.map((p, i) => {
        const x = CHART_PAD + i * step;
        const y = range === 0 ? CHART_HEIGHT / 2 : CHART_PAD + (1 - (Number(p.value) - min) / range) * (CHART_HEIGHT - CHART_PAD * 2);
        return { key: `p${i}`, cx: x.toFixed(1), cy: y.toFixed(1), title: `${formatDate(p.date)}: ${format(p.value)}` };
    });
    return {
        hasChart: true,
        points: coords.map((d) => `${d.cx},${d.cy}`).join(' '),
        dots: coords.length <= 31 ? coords : [],
        startLabel: formatDate(series[0].date),
        endLabel: formatDate(series[series.length - 1].date),
        minLabel: format(min),
        maxLabel: format(max),
        flat: range === 0
    };
}

function columnChart(points, color) {
    const series = points.filter((p) => p.value !== null && p.value !== undefined);
    if (!series.length) {
        return { hasChart: false };
    }
    const max = Math.max(1, ...series.map((p) => Number(p.value)));
    const total = series.reduce((sum, p) => sum + Number(p.value), 0);
    return {
        hasChart: true,
        total: whole(total),
        allZero: total === 0,
        bars: series.map((p, i) => ({
            key: `b${i}`,
            title: `${formatDate(p.date)}: ${whole(p.value)} views`,
            style: `height:${Math.max(2, (Math.max(0, Number(p.value)) / max) * 100)}%;background:${color}`
        })),
        startLabel: formatDate(series[0].date),
        endLabel: formatDate(series[series.length - 1].date)
    };
}

function formatMetric(value, format) {
    if (value === null || value === undefined) {
        return '—';
    }
    if (format === 'percent') {
        return pct(value);
    }
    if (format === 'seconds') {
        const total = Math.round(Number(value));
        const m = Math.floor(total / 60);
        const s = total % 60;
        return m ? `${m}m ${String(s).padStart(2, '0')}s` : `${s}s`;
    }
    if (format === 'minutes') {
        const total = Math.round(Number(value));
        return total >= 60 ? `${Math.floor(total / 60)}h ${total % 60}m` : `${total}m`;
    }
    return Number.isInteger(Number(value)) ? whole(value) : decimal(value, 1);
}

function formatDate(value) {
    if (!value) {
        return '';
    }
    const date = typeof value === 'string' && value.length === 10 ? new Date(`${value}T00:00:00`) : new Date(value);
    return DATE_FORMAT.format(date);
}

function whole(value) {
    return new Intl.NumberFormat(undefined, { maximumFractionDigits: 0 }).format(Number(value || 0));
}

function decimal(value, digits) {
    return new Intl.NumberFormat(undefined, { maximumFractionDigits: digits }).format(Number(value || 0));
}

function signed(value) {
    if (value === null || value === undefined) {
        return '—';
    }
    const n = Number(value);
    return `${n > 0 ? '+' : ''}${whole(n)}`;
}

function pct(value) {
    return value === null || value === undefined ? '—' : `${decimal(value, 1)}%`;
}