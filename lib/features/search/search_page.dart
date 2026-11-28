import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/theme.dart';
import '../../data/repositories/library_repository.dart';
import '../../shared/widgets/empty_state.dart';

class SearchPage extends ConsumerStatefulWidget {
  const SearchPage({super.key});

  @override
  ConsumerState<SearchPage> createState() => _SearchPageState();
}

class _SearchPageState extends ConsumerState<SearchPage> {
  final TextEditingController _controller = TextEditingController();
  String _submitted = '';

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit(String value) {
    final String query = value.trim();
    if (query.isEmpty) return;
    unawaited(ref.read(libraryRepositoryProvider).addSearchQuery(query));
    setState(() => _submitted = query);
  }

  void _useHistory(String query) {
    _controller.text = query;
    _submit(query);
  }

  @override
  Widget build(BuildContext context) {
    final List<String> history =
        ref.watch(searchHistoryProvider).value ?? const <String>[];

    return SafeArea(
      bottom: false,
      child: ListView(
        padding: const EdgeInsets.only(bottom: 28),
        children: <Widget>[
          const Padding(
            padding: EdgeInsets.fromLTRB(20, 16, 20, 16),
            child: Text(
              'Cari',
              style: TextStyle(
                fontSize: 26,
                fontWeight: FontWeight.w700,
                letterSpacing: -0.5,
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: TextField(
              controller: _controller,
              textInputAction: TextInputAction.search,
              onSubmitted: _submit,
              style: const TextStyle(fontSize: 14.5),
              decoration: InputDecoration(
                hintText: 'Lagu, artis, album…',
                hintStyle: const TextStyle(
                  color: HarmoniaColors.textMuted,
                  fontSize: 14,
                ),
                prefixIcon: const Icon(
                  Icons.search_rounded,
                  color: HarmoniaColors.textMuted,
                  size: 21,
                ),
                filled: true,
                fillColor: HarmoniaColors.surfaceHigh,
                contentPadding: const EdgeInsets.symmetric(vertical: 14),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
          ),
          if (_submitted.isNotEmpty)
            _PendingSearch(query: _submitted)
          else ...<Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 24, 12, 8),
              child: Row(
                children: <Widget>[
                  const Expanded(
                    child: Text(
                      'Pencarian terakhir',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  if (history.isNotEmpty)
                    TextButton(
                      onPressed: () => unawaited(
                        ref.read(libraryRepositoryProvider).clearSearchHistory(),
                      ),
                      style: TextButton.styleFrom(
                        foregroundColor: HarmoniaColors.textMuted,
                      ),
                      child: const Text('Hapus semua'),
                    ),
                ],
              ),
            ),
            if (history.isEmpty)
              const EmptyState(
                compact: true,
                icon: Icons.search_off_rounded,
                title: 'Belum ada pencarian',
                message:
                    'Katalog YouTube Music tersambung di M2. Sementara ini '
                    'pencarian hanya disimpan sebagai riwayat lokal.',
              )
            else
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: <Widget>[
                    for (final String query in history)
                      ActionChip(
                        label: Text(query),
                        avatar: const Icon(
                          Icons.history_rounded,
                          size: 15,
                          color: HarmoniaColors.textMuted,
                        ),
                        backgroundColor: HarmoniaColors.surfaceHigh,
                        side: BorderSide.none,
                        labelStyle: const TextStyle(
                          fontSize: 12.5,
                          color: Colors.white,
                        ),
                        onPressed: () => _useHistory(query),
                      ),
                  ],
                ),
              ),
          ],
        ],
      ),
    );
  }
}

class _PendingSearch extends StatelessWidget {
  const _PendingSearch({required this.query});

  final String query;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: <Widget>[
        const SizedBox(height: 8),
        EmptyState(
          icon: Icons.cloud_queue_rounded,
          title: '“$query”',
          message:
              'Mesin pencari YouTube Music belum tersambung. Hasil asli akan '
              'muncul di milestone M2.',
        ),
      ],
    );
  }
}
