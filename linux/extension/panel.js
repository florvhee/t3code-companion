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

export function activity(app, snapshot) {
    const panel = column('pico-panel');
    const bar = heading(panel, 'Activité', () => app.close());
    const privacy = app.titles ? 'Masquer les titres' : 'Afficher les titres';
    bar.insert_child_at_index(button(privacy, label(privacy), () => app.toggleTitles(), 'pico-small'), 1);
    if (!snapshot || snapshot.mood === 'offline') {
        panel.add_child(label(snapshot ? 'T3 indisponible · nouvel essai automatique' : 'Lecture de l’activité…', 'pico-detail'));
        return panel;
    }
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
        if (group.detail)
            info.add_child(label(group.detail, 'pico-detail'));
        line.add_child(info);
        const count = label(String(group.count), 'pico-number');
        count.style = 'color:' + colors[index];
        line.add_child(count);
        list.add_child(line);
        for (const item of group.items) {
            const entry = row('pico-row pico-entry');
            const desc = column();
            desc.x_expand = true;
            desc.add_child(label(item.title, 'pico-title'));
            for (const line of item.detail.split('\n'))
                desc.add_child(label(line, 'pico-detail'));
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
    if (app.openError)
        panel.add_child(label('Impossible d’ouvrir T3 Code.', 'pico-error'));
    const source = app.demo ? 'Démo' : 'Linux';
    panel.add_child(label(source + (app.titles ? '  ·  Titres masqués à la fermeture' : '  ·  Titres masqués'), 'pico-footer'));
    return panel;
}
