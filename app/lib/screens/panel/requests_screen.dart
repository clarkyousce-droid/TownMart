import 'package:flutter/material.dart';

import '../../core/theme.dart';
import '../../core/utils.dart';
import '../../state/app_scope.dart';
import '../../widgets/common.dart';

/// Requests section of the control panel — `requestsView` in
/// `admin-panel.html` + the request search handler in `app.js`.
class RequestsPanel extends StatefulWidget {
  const RequestsPanel({super.key});

  @override
  State<RequestsPanel> createState() => _RequestsScreenState();
}

class _RequestsScreenState extends State<RequestsPanel> {
  final _searchController = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _resolve(String requestId, String label) async {
    final controller = AppScope.of(context);
    final status = label.toLowerCase() == 'approve' ? 'approved' : 'denied';
    final error = await controller.run(
      () => controller.repo.resolveRequest(requestId, status),
    );
    if (!mounted) return;
    showAppToast(
      context,
      error ??
          (status == 'approved' ? 'Request approved.' : 'Request denied.'),
    );
  }

  @override
  Widget build(BuildContext context) {
    final controller = AppScope.of(context);
    final requests = controller.repo.requests(controller.activeBusinessId);
    final query = _query.trim().toLowerCase();
    final visible = requests.where((request) {
      final haystack =
          '${request.name} ${request.product} ${request.status}'.toLowerCase();
      return query.isEmpty || haystack.contains(query);
    }).toList(growable: false);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _heading(),
        const SizedBox(height: 16),
        _search(),
        const SizedBox(height: 18),
        if (visible.isEmpty)
          Container(
            constraints: const BoxConstraints(minHeight: 210),
            padding: const EdgeInsets.symmetric(vertical: 30, horizontal: 15),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Container(
                  width: 44,
                  height: 44,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: const Color(0xFFece3d8),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: const Text(
                    '◉',
                    style: TextStyle(fontSize: 22, color: Color(0xFFb86d37)),
                  ),
                ),
                const SizedBox(height: 13),
                const Text(
                  'No requests to review',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF4b443e),
                  ),
                ),
                const SizedBox(height: 5),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 360),
                  child: const Text(
                    'Staff stock requests will appear here when your backend '
                    'is connected.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 11,
                      height: 1.5,
                      color: Color(0xFF746c65),
                    ),
                  ),
                ),
              ],
            ),
          )
        else
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final request in visible) ...[
                _row(request),
                const SizedBox(height: 11),
              ],
            ],
          ),
      ],
    );
  }

  Widget _heading() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: const [
        Text(
          'Admin Panel',
          style: TextStyle(
            fontSize: 29,
            fontWeight: FontWeight.w500,
            letterSpacing: -0.6,
            color: Color(0xFF625e5a),
          ),
        ),
        SizedBox(height: 4),
        Text(
          'Requests',
          style: TextStyle(fontSize: 13, color: Color(0xFF746c65)),
        ),
      ],
    );
  }

  Widget _search() {
    return Container(
      width: 390,
      height: 34,
      padding: const EdgeInsets.symmetric(horizontal: 11),
      decoration: BoxDecoration(
        color: const Color(0xFFaaa9a8),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        children: [
          const Text(
            '⌕',
            style: TextStyle(fontSize: 13, color: Color(0xFF666666)),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: TextField(
              controller: _searchController,
              onChanged: (value) => setState(() => _query = value),
              style: const TextStyle(fontSize: 11, color: Color(0xFF3c3835)),
              decoration: const InputDecoration(
                isDense: true,
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                hintText: 'Search requests',
                hintStyle: TextStyle(fontSize: 11, color: Color(0xFF6f6b68)),
                contentPadding: EdgeInsets.zero,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _row(StockRequest request) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFFfff9f2),
        borderRadius: BorderRadius.circular(11),
        border: Border.all(color: const Color(0xFFe1b17b)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(
                  request.name,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFFbf6325),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Text(
                formatShortDate(request.date),
                style: const TextStyle(
                  fontSize: 10,
                  color: Color(0xFFbf6325),
                ),
              ),
            ],
          ),
          const SizedBox(height: 11),
          Text(
            'Request: ${request.quantity} more ${request.product}',
            style: const TextStyle(fontSize: 12, color: Color(0xFF5b4b3f)),
          ),
          const SizedBox(height: 11),
          if (request.status == 'pending')
            Wrap(
              spacing: 10,
              children: [
                AppButton(
                  label: 'Approve',
                  onPressed: () => _resolve(request.id, 'Approve'),
                ),
                AppButton(
                  label: 'Deny',
                  variant: AppButtonVariant.cancel,
                  onPressed: () => _resolve(request.id, 'Deny'),
                ),
              ],
            )
          else
            Text('Request ${request.status}', style: const TextStyle(fontSize: 11, color: AppColors.muted)),
        ],
      ),
    );
  }
}
