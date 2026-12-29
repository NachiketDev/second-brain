// Second Brain Gmail bridge: a read-only Apps Script web app. It can search and read your mail, nothing else.
// The brain calls it with a shared secret in the request body (Apps Script cannot read request headers).
// Setup: see docs/modules.md. Script properties: BRIDGE_SECRET (required), GMAIL_QUERY (optional, default "in:inbox").

function doPost(e) {
  var out = function (o) { return ContentService.createTextOutput(JSON.stringify(o)).setMimeType(ContentService.MimeType.JSON); };
  var props = PropertiesService.getScriptProperties();
  var body;
  try { body = JSON.parse(e.postData.contents); } catch (err) { return out({ error: 'bad json' }); }
  var secret = props.getProperty('BRIDGE_SECRET');
  if (!secret || body.secret !== secret) return out({ error: 'unauthorized' });

  if (body.action === 'search') {
    var after = Number(body.after || 0) || Math.floor(Date.now() / 1000) - 2 * 86400; // first run: the last 2 days
    var query = (props.getProperty('GMAIL_QUERY') || 'in:inbox') + ' after:' + after;
    var threads = GmailApp.search(query, 0, 50).map(function (t) {
      return { thread_id: t.getId(), subject: t.getFirstMessageSubject(), message_count: t.getMessageCount(),
               last_date_unix: Math.floor(t.getLastMessageDate().getTime() / 1000) };
    });
    return out({ threads: threads });
  }

  if (body.action === 'read') {
    var thread = GmailApp.getThreadById(String(body.thread_id || ''));
    if (!thread) return out({ error: 'thread not found' });
    var messages = thread.getMessages().map(function (m) {
      return { id: m.getId(), from: m.getFrom(), to: m.getTo(), cc: m.getCc(), subject: m.getSubject(),
               date_iso: m.getDate().toISOString(), date_unix: Math.floor(m.getDate().getTime() / 1000),
               body: m.getPlainBody().slice(0, 20000) };
    });
    return out({ thread_id: thread.getId(), subject: thread.getFirstMessageSubject(), messages: messages });
  }

  return out({ error: 'unknown action' });
}
