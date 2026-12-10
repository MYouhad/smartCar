const nodemailer = require('nodemailer');

const BREVO_API_URL = 'https://api.brevo.com/v3/smtp/email';

function buildOtpEmailHtml({ otp, expirationMinutes = 5 }) {
  return `
<!DOCTYPE html>
<html lang="en">
<head>
  <meta charset="UTF-8" />
  <meta name="viewport" content="width=device-width, initial-scale=1.0" />
  <title>SmartCar – University Email Verification</title>
</head>
<body style="margin:0;padding:0;background:#F7F5FD;font-family:Arial,Helvetica,sans-serif;color:#0D0D12;">
  <table role="presentation" width="100%" cellspacing="0" cellpadding="0" style="padding:32px 16px;">
    <tr>
      <td align="center">
        <table role="presentation" width="100%" cellspacing="0" cellpadding="0" style="max-width:520px;background:#FFFFFF;border-radius:20px;border:1px solid #DAD8E3;padding:32px;">
          <tr>
            <td>
              <h1 style="margin:0 0 8px;font-size:22px;color:#1F1FD1;">SmartCar</h1>
              <h2 style="margin:0 0 16px;font-size:18px;color:#0D0D12;">Verify your university email address</h2>
              <p style="margin:0 0 16px;font-size:14px;line-height:1.6;color:#6B6B7B;">
                Hello,<br/>
                You requested verification of your university email address on SmartCar. Enter the six-digit code below:
              </p>
              <div style="margin:24px 0;padding:18px;background:#F7F5FD;border:1px solid #C9C9F7;border-radius:14px;text-align:center;">
                <span style="font-size:32px;font-weight:700;letter-spacing:8px;color:#1F1FD1;">${otp}</span>
              </div>
              <p style="margin:0 0 12px;font-size:13px;line-height:1.5;color:#6B6B7B;">
                This code expires in <strong>${expirationMinutes} minutes</strong>. Do not share it with anyone.
              </p>
              <p style="margin:0;font-size:12px;line-height:1.5;color:#9A9AAA;">
                If you did not request this code, you can safely ignore this email.
              </p>
            </td>
          </tr>
        </table>
      </td>
    </tr>
  </table>
</body>
</html>`;
}

async function sendUniversityOtpEmail({ toEmail, otp, expirationMinutes = 5 }) {
  const apiKey = process.env.BREVO_API_KEY;
  const smtpUser = process.env.BREVO_SMTP_USER;
  const smtpHost = process.env.BREVO_SMTP_HOST || 'smtp-relay.brevo.com';
  const smtpPort = Number(process.env.BREVO_SMTP_PORT || 587);
  const senderEmail = process.env.BREVO_SENDER_EMAIL || 'no-reply@smartcar.ma';
  const senderName = process.env.BREVO_SENDER_NAME || 'SmartCar';

  if (!apiKey) {
    if (process.env.NODE_ENV === 'test') {
      return { skipped: true };
    }
    const error = new Error('BREVO_API_KEY is not configured on the server.');
    error.statusCode = 500;
    throw error;
  }

  const htmlContent = buildOtpEmailHtml({ otp, expirationMinutes });
  const subject = 'SmartCar – University Email Verification Code';

  if (smtpUser || apiKey.startsWith('xsmtpsib-')) {
    try {
      const transporter = nodemailer.createTransport({
        host: smtpHost,
        port: smtpPort,
        secure: smtpPort === 465,
        auth: {
          user: smtpUser || senderEmail,
          pass: apiKey,
        },
      });
      return await transporter.sendMail({
        from: `"${senderName}" <${senderEmail}>`,
        to: toEmail,
        subject,
        html: htmlContent,
      });
    } catch (smtpError) {
      console.error('Brevo SMTP error:', smtpError);
      const error = new Error('Unable to send university verification email via Brevo SMTP.');
      error.statusCode = 502;
      error.publicMessage = error.message;
      throw error;
    }
  }

  const response = await fetch(BREVO_API_URL, {
    method: 'POST',
    headers: {
      accept: 'application/json',
      'content-type': 'application/json',
      'api-key': apiKey,
    },
    body: JSON.stringify({
      sender: { name: senderName, email: senderEmail },
      to: [{ email: toEmail }],
      subject,
      htmlContent,
    }),
  });

  if (!response.ok) {
    const details = await response.text().catch(() => '');
    console.error('Brevo API error:', response.status, details);
    const error = new Error(
      response.status === 401
        ? 'Brevo API authentication failed. Please use a valid Brevo API v3 key (xkeysib-...).'
        : 'Unable to send university verification email via Brevo.',
    );
    error.statusCode = 502;
    error.publicMessage = error.message;
    throw error;
  }

  return response.json();
}

module.exports = {
  buildOtpEmailHtml,
  sendUniversityOtpEmail,
};
