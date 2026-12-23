import 'package:material_ui/material_ui.dart';

import '../data/alphabetical.dart';
import 'widgets.dart';

/// Letters offered by the quick filter: `#` (digits and symbols) and A-Z.
final List<String> filterLetters = [
  '#',
  for (var code = 0x41; code <= 0x5A; code++) String.fromCharCode(code),
];

/// Wraps a library list with a search field and a first-letter filter.
///
/// The widget owns the query and the selected letter, narrows [items] and
/// hands the visible ones to [builder]. Letters that have no item (given the
/// current search) are disabled, so the filter never leads to an empty list
/// by itself. Keeping the state here means a reload of the library (for
/// example while scanning) does not reset what the person typed.
class FilterableLibrary<T> extends StatefulWidget {
  const FilterableLibrary({
    super.key,
    required this.items,
    required this.nameOf,
    required this.searchFieldsOf,
    required this.searchHint,
    required this.builder,
  });

  /// Whole list, already in the order it should be shown.
  final List<T> items;

  /// Text whose first letter is used by the letter filter.
  final String Function(T item) nameOf;

  /// Texts the search looks into.
  final List<String> Function(T item) searchFieldsOf;

  final String searchHint;

  /// Builds the list for the items that passed the search and the letter.
  final Widget Function(BuildContext context, List<T> visible) builder;

  @override
  State<FilterableLibrary<T>> createState() => _FilterableLibraryState<T>();
}

class _FilterableLibraryState<T> extends State<FilterableLibrary<T>> {
  final TextEditingController _controller = TextEditingController();
  String _query = '';
  String? _letter;

  // Results are memoized: the shell rebuilds often (playback state, scan
  // progress) and a big library should not be filtered again every time.
  List<T>? _searchedFrom;
  String _searchedQuery = '';
  List<T> _searched = const [];
  Set<String> _letters = const {};
  List<T>? _visibleFrom;
  String? _visibleLetter;
  List<T> _visible = const [];

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _sync() {
    final items = widget.items;
    if (!identical(_searchedFrom, items) || _searchedQuery != _query) {
      _searchedFrom = items;
      _searchedQuery = _query;
      _searched = _query.trim().isEmpty
          ? items
          : [
              for (final item in items)
                if (matchesSearch(widget.searchFieldsOf(item), _query)) item,
            ];
      _letters = {
        for (final item in _searched) initialLetter(widget.nameOf(item)),
      };
      _visibleFrom = null;
    }
    if (!identical(_visibleFrom, _searched) || _visibleLetter != _letter) {
      _visibleFrom = _searched;
      _visibleLetter = _letter;
      final letter = _letter;
      _visible = letter == null
          ? _searched
          : [
              for (final item in _searched)
                if (initialLetter(widget.nameOf(item)) == letter) item,
            ];
    }
  }

  void _clearAll() {
    _controller.clear();
    setState(() {
      _query = '';
      _letter = null;
    });
  }

  void _clearQuery() {
    _controller.clear();
    setState(() => _query = '');
  }

  Widget _searchRow() {
    final active = _letter != null;
    final filterButton = active
        ? IconButton.filledTonal(
            tooltip: 'Filtrar por letra',
            icon: const Icon(Icons.filter_list),
            onPressed: _openLetterSheet,
          )
        : IconButton(
            tooltip: 'Filtrar por letra',
            icon: const Icon(Icons.filter_list),
            onPressed: _openLetterSheet,
          );
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 8, 4),
      child: Row(
        children: [
          Expanded(
            child: TextField(
              controller: _controller,
              textInputAction: TextInputAction.search,
              onChanged: (value) => setState(() => _query = value),
              decoration: InputDecoration(
                hintText: widget.searchHint,
                prefixIcon: const Icon(Icons.search),
                suffixIcon: _query.isEmpty
                    ? null
                    : IconButton(
                        tooltip: 'Limpar busca',
                        icon: const Icon(Icons.close),
                        onPressed: _clearQuery,
                      ),
                isDense: true,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(28),
                ),
              ),
            ),
          ),
          const SizedBox(width: 4),
          filterButton,
        ],
      ),
    );
  }

  /// Small tag under the search field while a letter filter is on, so the
  /// list never looks "mysteriously" short.
  Widget _activeLetterTag() {
    final letter = _letter;
    if (letter == null) return const SizedBox.shrink();
    return Align(
      alignment: Alignment.centerLeft,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
        child: InputChip(
          label: Text('Letra $letter'),
          visualDensity: VisualDensity.compact,
          onPressed: _openLetterSheet,
          onDeleted: () => setState(() => _letter = null),
        ),
      ),
    );
  }

  Widget _letterChip({
    required String label,
    required bool selected,
    required VoidCallback? onTap,
  }) {
    return ChoiceChip(
      label: Text(label),
      selected: selected,
      onSelected: onTap == null ? null : (_) => onTap(),
    );
  }

  /// Sheet with "Todas", "#" and A-Z. Letters with nothing to show (given the
  /// current search) are disabled. Picking one closes the sheet.
  Future<void> _openLetterSheet() async {
    FocusScope.of(context).unfocus();
    final chosen = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Filtrar por letra',
                style: Theme.of(sheetContext).textTheme.titleMedium,
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  _letterChip(
                    label: 'Todas',
                    selected: _letter == null,
                    onTap: () => Navigator.pop(sheetContext, ''),
                  ),
                  for (final letter in filterLetters)
                    _letterChip(
                      label: letter,
                      selected: _letter == letter,
                      onTap: _letters.contains(letter)
                          ? () => Navigator.pop(
                              sheetContext,
                              _letter == letter ? '' : letter,
                            )
                          : null,
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
    if (chosen == null || !mounted) return;
    setState(() => _letter = chosen.isEmpty ? null : chosen);
  }

  Widget _noResults() {
    final letter = _letter;
    final query = _query.trim();
    final String message;
    if (query.isNotEmpty && letter != null) {
      message = 'Nada começando com "$letter" para "$query".';
    } else if (query.isNotEmpty) {
      message = 'Nada encontrado para "$query". Confira a escrita ou tente '
          'só uma parte do nome.';
    } else {
      message = 'Nada começa com "$letter".';
    }
    return EmptyState(
      icon: Icons.search_off,
      title: 'Nenhum resultado',
      message: message,
      actionLabel: 'Limpar filtros',
      onAction: _clearAll,
    );
  }

  @override
  Widget build(BuildContext context) {
    _sync();
    final hasItems = widget.items.isNotEmpty;
    final Widget body;
    if (hasItems && _visible.isEmpty) {
      body = _noResults();
    } else {
      // Keyed by the filter so the list goes back to the top when it changes.
      body = KeyedSubtree(
        key: ValueKey('$_query|$_letter'),
        child: widget.builder(context, _visible),
      );
    }
    return Column(
      children: [
        if (hasItems) ...[_searchRow(), _activeLetterTag()],
        Expanded(child: body),
      ],
    );
  }
}
