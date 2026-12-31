import Clutter from 'gi://Clutter';
import Gio from 'gi://Gio';
import St from 'gi://St';

const center = Clutter.ActorAlign.CENTER;
const colors = ['#ffc37f', '#b7bdff', '#adc9e8', '#ff9b9b', '#80dabb'];
const symbols = ['avatar-default', 'system-run', 'preferences-system-time', 'dialog-error', 'object-select'];

function column(style = '') {
    return new St.BoxLayout({orientation: Clutter.Orientation.VERTICAL, style_class: style});
}

function row(style = '') {
    return new St.BoxLayout({style_class: style, y_align: center});
}

function label(text, style = '', expand = false) {
    return new St.Label({text, style_class: style, x_expand: expand, y_align: center});
}

function icon(name) {
    return new St.Icon({icon_name: name + '-symbolic', icon_size: 17, y_align: center});
}

function button(name, child, action, style = 'pico-action') {
    const widget = new St.Button({child, style_class: style, accessible_name: name,
        can_focus: true, x_expand: style !== 'pico-small', x_align: Clutter.ActorAlign.FILL});
    widget.connect('clicked', action);
    return widget;
}

export function portrait(path, name, size) {
    const file = Gio.File.new_for_path(path + '/' + name + '.png');
    return new St.Icon({gicon: new Gio.FileIcon({file}), icon_size: size, x_align: center});
}

function heading(panel, text, close) {
    const bar = row('pico-row');
    bar.add_child(label(text, 'pico-heading', true));
    bar.add_child(button('Fermer', icon('window-close'), close, 'pico-small'));
    panel.add_child(bar);
    return bar;
}

export function options(app) {
    const panel = column('pico-panel');
    heading(panel, 'Mascotte', () => app.close());
    const cards = row('pico-row');
    for (const name of ['Pico', 'Moka']) {
        const card = column();
        card.add_child(portrait(app.path, name, 64));
        card.add_child(label(name, 'pico-name'));
        cards.add_child(button(name, card, () => app.choose(name),
            'pico-card' + (app.mascot === name ? ' pico-selected' : '')));
    }
    panel.add_child(cards);
    const add = (symbol, text, action) => {
        const line = row('pico-row');
        line.add_child(icon(symbol));
        line.add_child(label(text, '', true));
        panel.add_child(button(text, line, action));
    };
    add('view-list', 'Afficher l’activité', () => app.open('activity'));
    add(app.hidden ? 'view-reveal' : 'view-conceal',
        (app.hidden ? 'Afficher ' : 'Masquer ') + app.mascot, () => app.toggleVisibility());
    add('go-bottom', 'Replacer en bas à droite', () => app.home());
    add('media-playback-start', app.demo ? 'Revenir à T3' : 'Voir les animations', () => app.toggleDemo());
    add('application-exit', 'Quitter Pico', () => app.quit());
    return panel;
}

export function activity(app, snapshot, previous) {
    // Keep buttons and the scroll view alive when only the elapsed times change.
    const lines = row => row.detail ? row.detail.split('\n') : [];
    const shape = snapshot?.groups?.map(group => [group.label, group.count, lines(group).length,
        group.items.map(item => [item.title, item.link, lines(item).length])]);
    const key = JSON.stringify([app.titles, app.openError, shape, snapshot?.mood === 'offline',
        snapshot?.sources, snapshot?.unavailable]);
    if (previous?.key === key) {
        for (const refresh of previous.updates)
            refresh(snapshot.groups);
        return previous;
    }
    const panel = column('pico-panel');
    const view = {widget: panel, key, updates: []};
    function addDetails(parent, getRow) {
        const values = lines(getRow(snapshot.groups));
        if (!values.length)
            return;
        const labels = values.map(line => {
            const widget = label(line, 'pico-detail');
            parent.add_child(widget);
            return widget;
        });
        view.updates.push(groups => {
            lines(getRow(groups)).forEach((line, i) => {
                if (labels[i].text !== line)
                    labels[i].text = line;
            });
        });
    }
    const bar = heading(panel, 'Activité', () => app.close());
    const privacy = app.titles ? 'Masquer les titres' : 'Afficher les titres';
    bar.insert_child_at_index(button(privacy, label(privacy), () => app.toggleTitles(), 'pico-small'), 1);
    if (!snapshot || snapshot.mood === 'offline') {
        panel.add_child(label(snapshot ? 'T3 indisponible · nouvel essai automatique' : 'Lecture de l’activité…', 'pico-detail'));
        return view;
    }
    if (snapshot.unavailable.length)
        panel.add_child(label('Indisponible · ' + snapshot.unavailable.join(', '), 'pico-detail'));
    const list = column('pico-groups');
    for (const [index, group] of snapshot.groups.entries()) {
        if (!group.count && (app.titles || index === 3))
            continue;
        const line = row('pico-row pico-group');
        const symbol = icon(symbols[index]);
        symbol.style = 'color:' + colors[index];
        line.add_child(symbol);
        const info = column();
        info.x_expand = true;
        info.add_child(label(group.label, 'pico-state'));
        addDetails(info, groups => groups[index]);
        line.add_child(info);
        const count = label(String(group.count), 'pico-number');
        count.style = 'color:' + colors[index];
        line.add_child(count);
        list.add_child(line);
        for (const [i, item] of group.items.entries()) {
            const entry = row('pico-row pico-entry');
            const desc = column();
            desc.x_expand = true;
            desc.add_child(label(item.title, 'pico-title'));
            addDetails(desc, groups => groups[index].items[i]);
            entry.add_child(desc);
            if (item.link) {
                entry.add_child(button('Ouvrir ce fil dans T3 Code', icon('go-next'),
                    () => app.navigate(item.link), 'pico-small'));
            }
            list.add_child(entry);
        }
    }
    if (!list.get_n_children())
        list.add_child(label('Aucune activité récente', 'pico-detail'));
    const scroll = new St.ScrollView({style_class: 'pico-list', overlay_scrollbars: true});
    scroll.set_policy(St.PolicyType.NEVER, St.PolicyType.AUTOMATIC);
    scroll.set_child(list);
    panel.add_child(scroll);
    view.scroll = scroll;
    const offset = previous?.scroll?.vadjustment.value;
    if (offset > 0) {
        const adjustment = scroll.vadjustment;
        const id = adjustment.connect('changed', () => {
            if (adjustment.upper > 0) {
                adjustment.disconnect(id);
                adjustment.value = offset;
            }
        });
    }
    if (app.openError)
        panel.add_child(label('Impossible d’ouvrir T3 Code.', 'pico-error'));
    panel.add_child(label(snapshot.sources.join(' · ') + (app.titles ? '  ·  Titres masqués à la fermeture' : '  ·  Titres masqués'), 'pico-footer'));
    return view;
}
