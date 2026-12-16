import 'package:material_ui/material_ui.dart';

import '../data/database.dart';
import '../data/models.dart';
import 'widgets.dart';

/// Monthly/yearly retrospective: a simple, static screen (no animations).
class RetrospectivePage extends StatefulWidget {
  const RetrospectivePage({super.key, required this.db, this.initialPeriod});

  final AuristenDatabase db;
  final StatsPeriod? initialPeriod;

  @override
  State<RetrospectivePage> createState() => _RetrospectivePageState();
}

class _RetrospectivePageState extends State<RetrospectivePage> {
  /// Only periods that already have listening history are listed, so the
  /// screen never opens on an empty month just because it is recent.
  List<StatsPeriod> _periods = const [];
  StatsPeriod? _period;
  Retrospective? _data;
  bool _loading = true;
  bool _loadingPeriods = true;

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    final periods = await widget.db.periodsWithHistory();
    if (!mounted) return;
    final requested = widget.initialPeriod;
    final selected = requested != null && periods.contains(requested)
        ? requested
        : (periods.isEmpty ? null : periods.first);
    setState(() {
      _periods = periods;
      _period = selected;
      _loadingPeriods = false;
      if (selected == null) _loading = false;
    });
    if (selected != null) await _load();
  }

  Future<void> _load() async {
    final period = _period;
    if (period == null) return;
    setState(() => _loading = true);
    final data = await widget.db.retrospective(period);
    if (!mounted) return;
    setState(() {
      _data = data;
      _loading = false;
    });
  }

  Future<void> _selectPeriod(StatsPeriod? period) async {
    if (period == null || period == _period) return;
    setState(() => _period = period);
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Retrospectiva')),
      body: Column(
        children: [
          if (_loadingPeriods)
            const LinearProgressIndicator(minHeight: 2)
          else if (_periods.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
              child: Row(
                children: [
                  Expanded(
                    child: DropdownButtonFormField<StatsPeriod>(
                      key: ValueKey(_period?.key ?? 'periodo'),
                      initialValue: _period,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'Período',
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                      items: [
                        for (final period in _periods)
                          DropdownMenuItem(
                            value: period,
                            child: Text(
                              period.isYear
                                  ? 'Ano ${period.label}'
                                  : period.label,
                            ),
                          ),
                      ],
                      onChanged: _selectPeriod,
                    ),
                  ),
                ],
              ),
            ),
          Expanded(child: _body()),
        ],
      ),
    );
  }

  Widget _body() {
    if (_loadingPeriods || _loading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_periods.isEmpty) {
      return const EmptyState(
        icon: Icons.insights,
        title: 'Nenhuma retrospectiva ainda',
        message:
            'A retrospectiva aparece quando você ouve música. Só os meses '
            'e anos com histórico são mostrados.',
      );
    }
    final data = _data;
    if (data == null) return const SizedBox.shrink();
    if (!data.hasData) {
      return EmptyState(
        icon: Icons.insights,
        title: 'Nada ouvido neste período',
        message:
            '${data.period.label} ainda não tem reproduções registradas. '
            'Ouça algumas músicas e volte para ver os destaques.',
      );
    }
    final theme = Theme.of(context);
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
      children: [
        Row(
          children: [
            Expanded(
              child: _Metric(
                label: 'Tempo ouvido',
                value: formatTotal(data.totalListenedMs),
                icon: Icons.headphones,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _Metric(
                label: 'Músicas reproduzidas',
                value: '${data.playCount}',
                icon: Icons.repeat,
              ),
            ),
          ],
        ),
        const SizedBox(height: 20),
        _Highlights(data: data),
        const SizedBox(height: 8),
        _Section(
          title: 'Mais ouvidas',
          subtitle: 'Reproduções concluídas (50% ou mais)',
          items: data.topTracks,
          valueLabel: (value) =>
              '$value ${value == 1 ? 'reprodução' : 'reproduções'}',
          showCover: true,
        ),
        _Section(
          title: 'Artistas',
          subtitle: 'Por tempo ouvido',
          items: data.topArtists,
          valueLabel: (value) => formatTotal(value),
          showCover: true,
        ),
        const SizedBox(height: 8),
        Text('Hábitos', style: theme.textTheme.titleMedium),
        const SizedBox(height: 8),
        Card(
          margin: EdgeInsets.zero,
          child: Column(
            children: [
              ListTile(
                leading: const Icon(Icons.today_outlined),
                title: const Text('Dia com mais reprodução'),
                subtitle: Text(
                  data.bestDay == null
                      ? 'Sem dados'
                      : '${_dayLabel(data.bestDay!.day)} • '
                            '${formatTotal(data.bestDay!.listenedMs)}',
                ),
              ),
              ListTile(
                leading: const Icon(Icons.local_fire_department_outlined),
                title: const Text('Maior sequência de dias'),
                subtitle: Text(
                  data.longestStreakDays == 1
                      ? '1 dia seguido'
                      : '${data.longestStreakDays} dias seguidos',
                ),
              ),
              if (data.period.isYear)
                ListTile(
                  leading: const Icon(Icons.calendar_month_outlined),
                  title: const Text('Mês com mais reprodução'),
                  subtitle: Text(
                    data.bestMonth == null
                        ? 'Sem dados'
                        : '${data.bestMonth!.label} • '
                              '${formatTotal(data.bestMonth!.value)}',
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _Metric extends StatelessWidget {
  const _Metric({required this.label, required this.value, required this.icon});

  final String label;
  final String value;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, color: theme.colorScheme.primary),
            const SizedBox(height: 8),
            Text(value, style: theme.textTheme.headlineSmall),
            Text(label, style: theme.textTheme.bodySmall),
          ],
        ),
      ),
    );
  }
}

class _Highlights extends StatelessWidget {
  const _Highlights({required this.data});

  final Retrospective data;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final track = data.topTracks.isEmpty ? null : data.topTracks.first;
    final artist = data.topArtists.isEmpty ? null : data.topArtists.first;

    Widget tile(RankedItem? item, String label, String value) {
      return Expanded(
        child: Card(
          margin: EdgeInsets.zero,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TrackCover(path: item?.coverPath, size: 56, radius: 8),
                const SizedBox(height: 8),
                Text(label, style: theme.textTheme.labelSmall),
                Text(
                  item?.label ?? '—',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodyMedium,
                ),
                Text(value, style: theme.textTheme.bodySmall),
              ],
            ),
          ),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Destaques', style: theme.textTheme.titleMedium),
        const SizedBox(height: 8),
        Row(
          children: [
            tile(
              track,
              'Música',
              track == null ? '' : '${track.value} reproduções',
            ),
            const SizedBox(width: 8),
            tile(
              artist,
              'Artista',
              artist == null ? '' : formatTotal(artist.value),
            ),
          ],
        ),
      ],
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({
    required this.title,
    required this.subtitle,
    required this.items,
    required this.valueLabel,
    this.showCover = false,
  });

  final String title;
  final String subtitle;
  final List<RankedItem> items;
  final String Function(int value) valueLabel;
  final bool showCover;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    if (items.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 20),
        Text(title, style: theme.textTheme.titleMedium),
        Text(subtitle, style: theme.textTheme.bodySmall),
        const SizedBox(height: 4),
        for (var index = 0; index < items.length; index++)
          ListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            leading: showCover
                ? TrackCover(path: items[index].coverPath, size: 40)
                : SizedBox(
                    width: 40,
                    child: Center(
                      child: Text(
                        '${index + 1}',
                        style: theme.textTheme.titleMedium,
                      ),
                    ),
                  ),
            title: Text(
              items[index].label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            subtitle:
                items[index].subtitle == null ||
                    items[index].subtitle!.isEmpty ||
                    items[index].subtitle == items[index].label
                ? null
                : Text(
                    items[index].subtitle!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
            trailing: Text(valueLabel(items[index].value)),
          ),
      ],
    );
  }
}

const _months = StatsPeriod.monthNames;

String _dayLabel(String day) {
  final parsed = DateTime.tryParse(day);
  if (parsed == null) return day;
  return '${parsed.day} de ${_months[parsed.month - 1].toLowerCase()} de ${parsed.year}';
}
