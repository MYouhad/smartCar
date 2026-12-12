import 'package:smartcar/features/home/presentation/widgets/app_drawer.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../providers/reviews_provider.dart';

class ReviewFormPage extends ConsumerStatefulWidget {
  const ReviewFormPage({
    super.key,
    required this.tripId,
    required this.revieweeId,
    this.revieweeName,
    this.routeLabel,
  });

  final String tripId;
  final String revieweeId;
  final String? revieweeName;
  final String? routeLabel;

  @override
  ConsumerState<ReviewFormPage> createState() => _ReviewFormPageState();
}

class _ReviewFormPageState extends ConsumerState<ReviewFormPage> {
  final _commentController = TextEditingController();
  int _rating = 5;
  bool _submitting = false;
  String? _error;

  @override
  void dispose() {
    _commentController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_submitting) return;
    setState(() {
      _submitting = true;
      _error = null;
    });

    try {
      final trimmed = _commentController.text.trim();
      await ref.read(reviewsRepositoryProvider).create(
            tripId: widget.tripId,
            revieweeId: widget.revieweeId,
            rating: _rating,
            comment: trimmed.isEmpty ? null : trimmed,
          );
      ref.invalidate(tripReviewsProvider(widget.tripId));
      ref.invalidate(userReviewsProvider(widget.revieweeId));
      ref.invalidate(userReviewSummaryProvider(widget.revieweeId));
      ref.invalidate(myReviewSummaryProvider);
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = 'Could not submit review: $error');
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final targetName = widget.revieweeName?.trim().isNotEmpty == true
        ? widget.revieweeName!
        : 'this member';
    return Scaffold(
      drawer: const AppDrawer(),
      appBar: AppBar(
          leadingWidth: 96,
          leading: const DrawerNavigation(),
          title: const Text('Leave a review')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            if (widget.routeLabel != null) ...[
              Text(widget.routeLabel!,
                  style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 6),
            ],
            Text(
              'Rate your trip with $targetName',
              style: Theme.of(context).textTheme.bodyMedium,
            ),
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: List.generate(5, (index) {
                final star = index + 1;
                return IconButton(
                  tooltip: '$star star${star == 1 ? '' : 's'}',
                  onPressed:
                      _submitting ? null : () => setState(() => _rating = star),
                  icon: Icon(
                    star <= _rating
                        ? Icons.star_rounded
                        : Icons.star_border_rounded,
                    color: Colors.amber,
                    size: 36,
                  ),
                );
              }),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _commentController,
              maxLength: 500,
              maxLines: 4,
              enabled: !_submitting,
              decoration: const InputDecoration(
                labelText: 'Comment (optional)',
                hintText: 'Share how the ride went...',
                border: OutlineInputBorder(),
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: 12),
              Text(_error!, style: const TextStyle(color: Colors.red)),
            ],
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: _submitting ? null : _submit,
                child: _submitting
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Text('Submit review'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
