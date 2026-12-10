String verificationStatusLabel(Object? status) {
  return switch (status?.toString().trim().toUpperCase()) {
    'PENDING' => 'Pending review',
    'APPROVED' => 'Approved',
    'REJECTED' || 'DECLINED' => 'Declined',
    'NOT_SUBMITTED' => 'Not submitted',
    null || '' => 'Unknown',
    _ => 'Under review',
  };
}
