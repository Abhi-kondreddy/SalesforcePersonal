"""Generates the record page header buttons: LWC bundles, quick actions, flexipage dynamic actions, layout action lists."""
import os
import re

ROOT = os.path.join(os.path.dirname(__file__), '..', 'force-app', 'main', 'default')
API = '67.0'

CLOSED_TODO = ['Completed', 'Cancelled', 'Abandoned', 'Missed']
CLOSED_IDEA = ['Posted', 'Archived', 'Dropped']


def eq(field, value=None):
    return (field, 'EQUAL', value)


def ne(field, value=None):
    return (field, 'NE', value)


def any_of(field, values):
    return {'logic': ' OR '.join(str(i + 1) for i in range(len(values))), 'criteria': [eq(field, v) for v in values]}


def all_of(*criteria):
    return {'logic': None, 'criteria': list(criteria)}


def none_of(field, values, *extra):
    return all_of(*([ne(field, v) for v in values] + list(extra)))


def run(name, label, key, rule=None, nav=False, confirm=None):
    return dict(kind='run', name=name, label=label, key=key, rule=rule, nav=nav, confirm=confirm)


def pick(name, label, key, rule=None, picker=None):
    return dict(kind='pick', name=name, label=label, key=key, rule=rule, picker=picker)


def custom(name, label, body, rule=None):
    return dict(kind='custom', name=name, label=label, body=body, rule=rule)


def create(name, label, target, parent, fields, rule=None):
    return dict(kind='create', name=name, label=label, target=target, parent=parent, fields=fields, rule=rule)


TODO_OPEN = none_of('Status__c', CLOSED_TODO)
IDEA_OPEN = none_of('Stage__c', CLOSED_IDEA)

OBJECTS = [
    dict(object='To_Do__c', prefix='todo', page='To_Do_Record_Page', layout='To_Do__c-To-Do Layout', standard=['Edit', 'Delete'], actions=[
        run('Mark_as_Priority', 'Mark as Priority', 'todo.priority', none_of('Status__c', CLOSED_TODO, eq('Is_Priority__c', 'false'))),
        run('Remove_from_Priority', 'Remove from Priority', 'todo.unpriority', all_of(eq('Is_Priority__c', 'true'))),
        run('Start', 'Start', 'todo.start', any_of('Status__c', ['New', 'Planned', 'Prioritized', 'On Hold'])),
        custom('Log_Progress', 'Log Progress', 'logProgress', TODO_OPEN),
        run('Mark_Complete', 'Mark Complete', 'todo.complete', TODO_OPEN),
        run('Snooze_to_Tomorrow', 'Snooze to Tomorrow', 'todo.snooze', TODO_OPEN),
        run('Abandon', 'Abandon', 'todo.cancel', TODO_OPEN,
            confirm=('Abandon this to-do?', 'It moves to Cancelled and leaves your lists. You can reopen it later by changing the status.')),
        run('Open_Rule', 'Open Rule', 'todo.openRule', all_of(ne('Recurring_To_Do__r.Name')), nav=True),
    ]),
    dict(object='Recurring_To_Do__c', prefix='recurring', page='Recurring_To_Do_Record_Page', layout='Recurring_To_Do__c-Recurring To-Do Layout',
         standard=['Edit', 'Clone', 'Delete'], actions=[
        run('Generate_Next_Now', 'Generate Next Now', 'recurring.generate', all_of(eq('Is_Active__c', 'true'))),
        run('Pause', 'Pause', 'recurring.pause', all_of(eq('Is_Active__c', 'true'))),
        run('Resume', 'Resume', 'recurring.resume', all_of(eq('Is_Active__c', 'false'))),
    ]),
    dict(object='Content_Idea__c', prefix='idea', page='Content_Idea_Record_Page', layout='Content_Idea__c-Content Idea Layout',
         standard=['Edit', 'Clone', 'Delete'], actions=[
        run('Next_Stage', 'Next Stage', 'idea.next', IDEA_OPEN),
        run('Mark_as_Priority', 'Mark as Priority', 'idea.priority', none_of('Stage__c', CLOSED_IDEA, eq('Is_Priority__c', 'false'))),
        run('Remove_from_Priority', 'Remove from Priority', 'idea.unpriority', all_of(eq('Is_Priority__c', 'true'))),
        pick('Link_Posted_Video', 'Link Posted Video', 'idea.linkPost', none_of('Stage__c', ['Archived', 'Dropped']),
             picker=dict(label='Link a posted video', confirmLabel='Link', emptyMessage='Every live post is already linked to an idea.')),
        run('Drop_Idea', 'Drop Idea', 'idea.drop', IDEA_OPEN,
            confirm=('Drop this idea?', 'It moves to Dropped and leaves the pipeline board.')),
    ]),
    dict(object='Content_Shot__c', prefix='shot', page='Content_Shot_Record_Page', layout='Content_Shot__c-Content Shot Layout',
         standard=['Edit', 'Delete'], actions=[
        run('Mark_Shot', 'Mark Shot', 'shot.shot', any_of('Status__c', ['Idea', 'Planned'])),
        run('Mark_Edited', 'Mark Edited', 'shot.edited', all_of(eq('Status__c', 'Shot'))),
        run('Mark_Posted', 'Mark Posted', 'shot.posted', any_of('Status__c', ['Shot', 'Edited'])),
    ]),
    dict(object='Posted_Content__c', prefix='post', page='Posted_Content_Record_Page', layout='Posted_Content__c-Posted Content Layout',
         standard=['Edit', 'Delete'], actions=[
        run('Open_on_Platform', 'Open on Platform', 'post.open', all_of(ne('Post_Url__c'))),
        pick('Link_to_Idea', 'Link to Idea', 'post.linkIdea', all_of(eq('Content_Idea__r.Name')),
             picker=dict(label='Link to an idea', confirmLabel='Link', emptyMessage='There are no open ideas to link.')),
        run('Stop_Tracking', 'Stop Tracking', 'post.stopTracking', all_of(ne('Tracking_Status__c', 'Stopped'))),
        run('Resume_Tracking', 'Resume Tracking', 'post.resumeTracking', all_of(eq('Tracking_Status__c', 'Stopped'))),
    ]),
    dict(object='Social_Account__c', prefix='account', page='Social_Account_Record_Page', layout='Social_Account__c-Social Account Layout',
         standard=['Edit', 'Delete'], actions=[
        run('Sync_Now', 'Sync Now', 'account.sync', all_of(eq('Sync_Mode__c', 'API'), eq('Is_Active__c', 'true'))),
        custom('Log_Snapshot', 'Log Snapshot', 'logSnapshot', all_of(eq('Sync_Mode__c', 'Manual'), eq('Is_Active__c', 'true'))),
        run('Activate', 'Activate', 'account.activate', all_of(eq('Is_Active__c', 'false'))),
        run('Deactivate', 'Deactivate', 'account.deactivate', all_of(eq('Is_Active__c', 'true'))),
    ]),
    dict(object='Trip__c', prefix='trip', page='Trip_Record_Page', layout='Trip__c-Trip Layout', standard=['Edit', 'Clone', 'Delete'], actions=[
        run('Start_Trip', 'Start Trip', 'trip.start', any_of('Status__c', ['Idea', 'Planning', 'Booked'])),
        run('Complete_Trip', 'Complete Trip', 'trip.complete', all_of(eq('Status__c', 'In Progress'))),
        create('New_Booking', 'New Booking', 'Booking__c', 'Trip__c',
               [('Name', 'Required'), ('Booking_Type__c', 'Required'), ('Cost__c', 'Edit'), ('Payment_Status__c', 'Edit'),
                ('Start_Date_Time__c', 'Edit'), ('End_Date_Time__c', 'Edit'), ('Confirmation_Number__c', 'Edit'), ('Booking_Link__c', 'Edit')],
               none_of('Status__c', ['Completed', 'Cancelled'])),
        create('New_Place', 'New Place', 'Place_To_Visit__c', 'Trip__c',
               [('Name', 'Required'), ('Category__c', 'Edit'), ('Priority__c', 'Required'), ('Status__c', 'Required'),
                ('Planned_Time__c', 'Edit'), ('Map_Link__c', 'Edit')],
               none_of('Status__c', ['Cancelled'])),
        pick('Copy_Packing_List', 'Copy Packing List', 'trip.copyPacking', none_of('Status__c', ['Completed', 'Cancelled']),
             picker=dict(label='Copy packing list from', confirmLabel='Copy', emptyMessage='No other trip has a packing list yet.')),
    ]),
    dict(object='Booking__c', prefix='booking', page='Booking_Record_Page', layout='Booking__c-Booking Layout', standard=['Edit', 'Delete'], actions=[
        run('Mark_Paid', 'Mark Paid', 'booking.paid', none_of('Payment_Status__c', ['Paid', 'Refunded'])),
    ]),
    dict(object='Place_To_Visit__c', prefix='place', page='Place_Record_Page', layout='Place_To_Visit__c-Place to Visit Layout',
         standard=['Edit', 'Delete'], actions=[
        pick('Mark_Visited', 'Mark Visited', 'place.visited', any_of('Status__c', ['Wishlist', 'Scheduled']),
             picker=dict(label='How was it?', confirmLabel='Mark visited', options=[
                 ('No rating', ''), ('5 - Loved it', '5'), ('4 - Great', '4'), ('3 - Good', '3'), ('2 - Meh', '2'), ('1 - Skip next time', '1')])),
        run('Skip', 'Skip', 'place.skip', any_of('Status__c', ['Wishlist', 'Scheduled'])),
    ]),
    dict(object='Expense__c', prefix='expense', page='Expense_Record_Page', layout=None, standard=['Edit', 'Clone', 'Delete'], actions=[]),
    dict(object='Expense_Category__c', prefix='category', page='Expense_Category_Record_Page', layout=None, standard=['Edit', 'Delete'], actions=[
        custom('Add_Expense', 'Add Expense', 'addExpense', all_of(eq('Is_Active__c', 'true'))),
        run('Activate', 'Activate', 'category.activate', all_of(eq('Is_Active__c', 'false'))),
        run('Deactivate', 'Deactivate', 'category.deactivate', all_of(eq('Is_Active__c', 'true'))),
    ]),
    dict(object='Fitness_Goal__c', prefix='goal', page='Fitness_Goal_Record_Page', layout='Fitness_Goal__c-Fitness Goal Layout',
         standard=['Edit', 'Delete'], actions=[
        custom('Log_Weight', 'Log Weight', 'logWeight', all_of(eq('Active__c', 'true'))),
        custom('Log_Food', 'Log Food', 'logFood', all_of(eq('Active__c', 'true'))),
        run('Make_Active', 'Make Active', 'goal.activate', all_of(eq('Active__c', 'false'))),
    ]),
    dict(object='Weekly_Snapshot__c', prefix='snapshot', page='Weekly_Snapshot_Record_Page', layout='Weekly_Snapshot__c-Weekly Snapshot Layout',
         standard=['Delete'], actions=[
        run('Recalculate', 'Recalculate', 'snapshot.recalculate'),
    ]),
]


def camel(prefix, name):
    parts = name.split('_')
    return prefix + ''.join(p[:1].upper() + p[1:].lower() for p in parts) + 'Action'


def js_string(value):
    return "'" + value.replace('\\', '\\\\').replace("'", "\\'") + "'"


CUSTOM_BODIES = {
    'logProgress': ('''import { LightningElement, api } from 'lwc';
import run from '@salesforce/apex/RecordActionController.run';
import TodoProgressLogger from 'c/todoProgressLogger';
import { messageOf, refresh, toast } from 'c/recordActionUtils';
''', '''        try {
            const info = await run({ recordId: this.recordId, action: 'todo.progressInfo', value: null });
            await TodoProgressLogger.open({
                size: 'full',
                todoId: this.recordId,
                todoName: info.name,
                currentPercent: info.percent
            });
            await refresh(this.recordId);
        } catch (error) {
            toast(this, messageOf(error), 'error');
        }'''),
    'logSnapshot': ('''import { LightningElement, api } from 'lwc';
import { NavigationMixin } from 'lightning/navigation';
''', '''        this[NavigationMixin.Navigate]({
            type: 'standard__navItemPage',
            attributes: { apiName: 'Quick_Social_Log' }
        });'''),
    'addExpense': ('''import { LightningElement, api } from 'lwc';
import MainShortcutModal from 'c/mainShortcutModal';
import { refresh } from 'c/recordActionUtils';
''', '''        await MainShortcutModal.open({ size: 'full', mode: 'expense', categoryId: this.recordId });
        await refresh(this.recordId);'''),
    'logWeight': ('''import { LightningElement, api } from 'lwc';
import MainShortcutModal from 'c/mainShortcutModal';
import { refresh } from 'c/recordActionUtils';
''', '''        await MainShortcutModal.open({ size: 'full', mode: 'weight' });
        await refresh(this.recordId);'''),
    'logFood': ('''import { LightningElement, api } from 'lwc';
import MainShortcutModal from 'c/mainShortcutModal';
import { refresh } from 'c/recordActionUtils';
''', '''        await MainShortcutModal.open({ size: 'full', mode: 'food' });
        await refresh(this.recordId);'''),
}


def bundle_js(cls, action):
    kind = action['kind']
    nav = action.get('nav') or action.get('body') == 'logSnapshot'
    base = 'NavigationMixin(LightningElement)' if nav else 'LightningElement'
    if kind == 'custom':
        imports, body = CUSTOM_BODIES[action['body']]
        if nav and 'lightning/navigation' not in imports:
            imports += "import { NavigationMixin } from 'lightning/navigation';\n"
    else:
        imports = "import { LightningElement, api } from 'lwc';\n"
        if nav:
            imports += "import { NavigationMixin } from 'lightning/navigation';\n"
        if kind == 'run' and action.get('confirm'):
            imports += "import LightningConfirm from 'lightning/confirm';\n"
        helper = 'runAction' if kind == 'run' else 'pickAndRun'
        imports += "import { %s } from 'c/recordActionUtils';\n" % helper
        if kind == 'run' and action.get('confirm'):
            title, message = action['confirm']
            body = '''        const confirmed = await LightningConfirm.open({
            label: %s,
            message: %s,
            theme: 'warning'
        });
        if (confirmed) {
            await runAction(this, %s);
        }''' % (js_string(title), js_string(message), js_string(action['key']))
        elif kind == 'run':
            body = '        await runAction(this, %s);' % js_string(action['key'])
        else:
            picker = action['picker']
            lines = ['            label: %s' % js_string(picker['label']), '            confirmLabel: %s' % js_string(picker['confirmLabel'])]
            if picker.get('emptyMessage'):
                lines.append('            emptyMessage: %s' % js_string(picker['emptyMessage']))
            if picker.get('options'):
                opts = ',\n'.join('                { label: %s, value: %s }' % (js_string(l), js_string(v)) for l, v in picker['options'])
                lines.append('            options: [\n%s\n            ]' % opts)
            body = '        await pickAndRun(this, %s, {\n%s\n        });' % (js_string(action['key']), ',\n'.join(lines))
    return '''%s
export default class %s extends %s {
    @api recordId;

    @api async invoke() {
%s
    }
}
''' % (imports, cls, base, body)


def bundle_meta(obj, action):
    return '''<?xml version="1.0" encoding="UTF-8"?>
<LightningComponentBundle xmlns="http://soap.sforce.com/2006/04/metadata">
    <apiVersion>%s</apiVersion>
    <isExposed>true</isExposed>
    <masterLabel>%s</masterLabel>
    <description>Record page button: %s.</description>
    <targets>
        <target>lightning__RecordAction</target>
    </targets>
    <targetConfigs>
        <targetConfig targets="lightning__RecordAction">
            <actionType>Action</actionType>
            <objects>
                <object>%s</object>
            </objects>
        </targetConfig>
    </targetConfigs>
</LightningComponentBundle>
''' % (API, action['label'], action['label'], obj)


def lwc_quick_action(label, bundle):
    return '''<?xml version="1.0" encoding="UTF-8"?>
<QuickAction xmlns="http://soap.sforce.com/2006/04/metadata">
    <label>%s</label>
    <lightningWebComponent>%s</lightningWebComponent>
    <optionsCreateFeedItem>false</optionsCreateFeedItem>
    <type>LightningWebComponent</type>
</QuickAction>
''' % (label, bundle)


def create_quick_action(action):
    half = (len(action['fields']) + 1) // 2
    columns = [action['fields'][:half], action['fields'][half:]]
    col_xml = ''
    for column in columns:
        items = ''.join('''            <quickActionLayoutItems>
                <emptySpace>false</emptySpace>
                <field>%s</field>
                <uiBehavior>%s</uiBehavior>
            </quickActionLayoutItems>
''' % field for field in column)
        col_xml += '        <quickActionLayoutColumns>\n%s        </quickActionLayoutColumns>\n' % items
    return '''<?xml version="1.0" encoding="UTF-8"?>
<QuickAction xmlns="http://soap.sforce.com/2006/04/metadata">
    <label>%s</label>
    <optionsCreateFeedItem>false</optionsCreateFeedItem>
    <quickActionLayout>
        <layoutSectionStyle>TwoColumnsLeftToRight</layoutSectionStyle>
%s    </quickActionLayout>
    <targetObject>%s</targetObject>
    <targetParentField>%s</targetParentField>
    <type>Create</type>
</QuickAction>
''' % (action['label'], col_xml, action['target'], action['parent'])


def rule_xml(rule, indent):
    if not rule:
        return ''
    pad = ' ' * indent
    out = pad + '<visibilityRule>\n'
    if rule['logic']:
        out += pad + '    <booleanFilter>%s</booleanFilter>\n' % rule['logic']
    for field, op, value in rule['criteria']:
        out += pad + '    <criteria>\n'
        out += pad + '        <leftValue>{!Record.%s}</leftValue>\n' % field
        out += pad + '        <operator>%s</operator>\n' % op
        if value is not None:
            out += pad + '        <rightValue>%s</rightValue>\n' % value
        out += pad + '    </criteria>\n'
    return out + pad + '</visibilityRule>\n'


ACTION_PROPS = ['actionNames', 'collapsed', 'enableActionsConfiguration', 'enableActionsInNative', 'hideChatterActions', 'numVisibleActions']
PROP_RE = re.compile(r'[ \t]*<componentInstanceProperties>\s*<name>(%s)</name>.*?</componentInstanceProperties>\n' % '|'.join(ACTION_PROPS), re.S)


def action_props(spec, dynamic):
    items = ''
    for action in spec['actions']:
        items += '                        <valueListItems>\n'
        items += '                            <value>%s.%s</value>\n' % (spec['object'], action['name'])
        items += rule_xml(action['rule'], 28)
        items += '                        </valueListItems>\n'
    for name in spec['standard']:
        items += '                        <valueListItems>\n                            <value>%s</value>\n                        </valueListItems>\n' % name
    if dynamic:
        props = [('numVisibleActions', '4')]
    else:
        props = [('collapsed', 'false'), ('enableActionsConfiguration', 'true'), ('enableActionsInNative', 'true'),
                 ('hideChatterActions', 'true'), ('numVisibleActions', '4')]
    prop_xml = ''.join('''                <componentInstanceProperties>
                    <name>%s</name>
                    <value>%s</value>
                </componentInstanceProperties>
''' % p for p in props)
    return '''                <componentInstanceProperties>
                    <name>actionNames</name>
                    <valueList>
%s                    </valueList>
                </componentInstanceProperties>
%s''' % (items, prop_xml)


def update_page(text, spec):
    for component, dynamic in (('force:highlightsPanel', False), ('record_flexipage:dynamicHighlights', True)):
        marker = '<componentName>%s</componentName>' % component
        at = text.find(marker)
        if at < 0:
            continue
        start = text.rfind('<componentInstance>\n', 0, at) + len('<componentInstance>\n')
        head = PROP_RE.sub('', text[start:at])
        return text[:start] + action_props(spec, dynamic) + head.lstrip('\n') + text[at:]
    return None


def platform_action_list(spec_actions, standard):
    rows = []
    for name in standard:
        rows.append((name, 'StandardButton'))
    rows = [(a, t) for a, t in rows if a == 'Edit'] + spec_actions + [(a, t) for a, t in rows if a != 'Edit']
    items = ''.join('''        <platformActionListItems>
            <actionName>%s</actionName>
            <actionType>%s</actionType>
            <sortOrder>%d</sortOrder>
        </platformActionListItems>
''' % (name, kind, i) for i, (name, kind) in enumerate(rows))
    return '    <platformActionList>\n        <actionListContext>Record</actionListContext>\n%s    </platformActionList>\n' % items


LAYOUT_ANCHORS = ['    <quickActionList>', '    <relatedContent>', '    <relatedLists>', '    <relatedObjects>',
                  '    <runAssignmentRulesDefault>', '    <showEmailCheckbox>']


def write(path, text):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, 'w') as handle:
        handle.write(text)


def update_layout(path, block):
    with open(path) as handle:
        text = handle.read()
    text = re.sub(r'    <platformActionList>\n(?:.*\n)*?    </platformActionList>\n', '', text)
    for anchor in LAYOUT_ANCHORS:
        index = text.find(anchor)
        if index >= 0:
            text = text[:index] + block + text[index:]
            break
    else:
        raise SystemExit('No anchor in ' + path)
    write(path, text)


def main():
    lwc_dir = os.path.join(ROOT, 'lwc')
    qa_dir = os.path.join(ROOT, 'quickActions')
    handled_layouts = set()
    for spec in OBJECTS:
        layout_actions = []
        for action in spec['actions']:
            full = '%s.%s' % (spec['object'], action['name'])
            if action['kind'] == 'create':
                write(os.path.join(qa_dir, full + '.quickAction-meta.xml'), create_quick_action(action))
            else:
                bundle = camel(spec['prefix'], action['name'])
                cls = bundle[0].upper() + bundle[1:]
                write(os.path.join(lwc_dir, bundle, bundle + '.js'), bundle_js(cls, action))
                write(os.path.join(lwc_dir, bundle, bundle + '.js-meta.xml'), bundle_meta(spec['object'], action))
                write(os.path.join(qa_dir, full + '.quickAction-meta.xml'), lwc_quick_action(action['label'], bundle))
            layout_actions.append((full, 'QuickAction'))

        page = os.path.join(ROOT, 'flexipages', spec['page'] + '.flexipage-meta.xml')
        with open(page) as handle:
            text = handle.read()
        text = update_page(text, spec)
        if text is None:
            raise SystemExit('No highlights panel in ' + page)
        write(page, text)

        if spec['layout']:
            update_layout(os.path.join(ROOT, 'layouts', spec['layout'] + '.layout-meta.xml'),
                          platform_action_list(layout_actions, spec['standard']))
            handled_layouts.add(spec['layout'] + '.layout-meta.xml')

    for name in sorted(os.listdir(os.path.join(ROOT, 'layouts'))):
        if name not in handled_layouts:
            update_layout(os.path.join(ROOT, 'layouts', name), platform_action_list([], ['Edit', 'Delete']))
            handled_layouts.add(name)
    print('layouts', len(handled_layouts))


if __name__ == '__main__':
    main()
