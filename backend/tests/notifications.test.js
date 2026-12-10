const { buildOtpEmailHtml } = require('../src/services/notifications/brevo.service');

describe('university verification email', () => {
  test('uses English copy and declares the English document language', () => {
    const html = buildOtpEmailHtml({ otp: '123456', expirationMinutes: 5 });

    expect(html).toContain('<html lang="en">');
    expect(html).toContain('Verify your university email address');
    expect(html).toContain('Enter the six-digit code below');
    expect(html).toContain('This code expires in');
    expect(html).toContain('If you did not request this code');
    expect(html).not.toContain('Bonjour');
  });
});
