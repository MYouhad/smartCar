import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_typography.dart';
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

  String _ratingLabel(int rating) {
    switch (rating) {
      case 1:
        return 'Poor';
      case 2:
        return 'Fair';
      case 3:
        return 'Good';
      case 4:
        return 'Very good';
      default:
        return 'Excellent!';
    }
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
      backgroundColor: const Color(0xFF090710),
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        foregroundColor: Colors.white,
        elevation: 0,
        title: Text(
          'Rate Your Ride',
          style: AppTypography.headlineSm.copyWith(color: Colors.white),
        ),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: const Color(0xFF17132B),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: const Color(0xFF2E284D)),
              ),
              child: Column(
                children: [
                  if (widget.routeLabel != null) ...[
                    Text(
                      widget.routeLabel!,
                      style: AppTypography.headlineSm
                          .copyWith(color: Colors.white),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 6),
                  ],
                  Text(
                    'How was your trip with $targetName?',
                    style: AppTypography.bodyMd
                        .copyWith(color: const Color(0xFFBDB8D9)),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 16),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: List.generate(5, (index) {
                      final star = index + 1;
                      return IconButton(
                        tooltip: '$star star${star == 1 ? '' : 's'}',
                        onPressed: _submitting
                            ? null
                            : () => setState(() => _rating = star),
                        icon: Icon(
                          star <= _rating
                              ? Icons.star_rounded
                              : Icons.star_border_rounded,
                          color: Colors.amber,
                          size: 38,
                        ),
                      );
                    }),
                  ),
                  Text(
                    _ratingLabel(_rating),
                    style: AppTypography.labelMd
                        .copyWith(color: const Color(0xFFB4F14E)),
                  ),
                  const SizedBox(height: 18),
                  TextField(
                    controller: _commentController,
                    maxLength: 500,
                    maxLines: 4,
                    enabled: !_submitting,
                    style: const TextStyle(color: Colors.white),
                    decoration: InputDecoration(
                      labelText: 'Comment (optional)',
                      labelStyle: const TextStyle(color: Color(0xFFA7A1C4)),
                      hintText: 'Share how the ride went...',
                      hintStyle: const TextStyle(color: Color(0xFF6F6A8E)),
                      filled: true,
                      fillColor: const Color(0xFF0E0B1A),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: const BorderSide(color: Color(0xFF2E284D)),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: const BorderSide(
                            color: AppColors.primaryContainer),
                      ),
                    ),
                  ),
                  if (_error != null) ...[
                    const SizedBox(height: 12),
                    Text(_error!,
                        style: const TextStyle(color: Colors.redAccent)),
                  ],
                  const SizedBox(height: 16),
                  SizedBox(
                    width: double.infinity,
                    height: 48,
                    child: FilledButton(
                      style: FilledButton.styleFrom(
                        backgroundColor: const Color(0xFFB4F14E),
                        foregroundColor: const Color(0xFF090710),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      onPressed: _submitting ? null : _submit,
                      child: _submitting
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Color(0xFF090710),
                              ),
                            )
                          : const Text(
                              'Submit review',
                              style: TextStyle(fontWeight: FontWeight.w700),
                            ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
