# Messages

Status: built with lots C6 and C7 of Grassfield Connect (ADR-0103; cahier des charges R-6.16). Requirements **CN-19** and **CN-21** of `docs/specs/connect.md`.

Grassfield Messages (`apps/messages`, `grassfield-messages`, app id `org.grassfield.Messages`) shows the SMS of an Android phone, and the SMS and iMessages of
an iPhone, connected with Grassfield Connect, and answers them. The phone keeps the messages: the app is a window on them, and nothing of a message, a contact or
a draft is written on this computer.

What it is not: a messenger of its own. WhatsApp, Signal, Messenger and the others give their messages to nobody but their own app;
they are answered in their notification (CN-11), or on their maker's page for an iPhone (CN-23).

## Behaviour

| # | Rule |
|---|---|
| MS-1 | **Opens** from Quick Settings › Connect (Open Its Messages, on a phone that gives them; an iPhone is not listed there), from Search and from Apps. Its entry is `NoDisplay`, so that no other list of the computer has it (Files, Settings, another session), and the shell lists it while Connect is on (`shell/services/Apps.qml`). One window per user: a second launch brings it forward, on the phone asked for (`--phone=<id>`). |
| MS-2 | **Says why it is empty** (R-6.16.6): Connect is off, no phone is added (both: Connect Settings…), the phone is away, it does not give its messages (what to do on it), they are not allowed here (Allow, the `messages` permission, or the iPhone's switch), the iPhone's owner has not allowed them on it (what to do there; Connect Settings…), or it was asked and has not answered. An iPhone is "near, with Bluetooth on", another phone "on the same network". |
| MS-3 | **Conversations**: the newest first, with whom (the phone's contacts, else the number), when, and the last words on two lines; “You:” before one's own, “Not sent:” before one the phone could not send. Unread ones have their name in bold and a short upright line; they lose both when they are opened **here**. The phone's own mark is not changed: an Android phone's protocol has no word for it, and an iPhone's is changed by an answer only. |
| MS-4 | **Search** finds a name, a number or the last words of a conversation. The phone is not asked to search older messages: it cannot. |
| MS-5 | **A thread** opens at its end and reads upwards. It stays on the newest message, whole, whatever comes above it or under it; once the person has gone up it stays where it is read, until they come back to the end, send a message or open another conversation; forty messages at a time are asked, more as its top comes near, a thousand at most. The day, then who and when above each run of messages. A message's words are plain text: selected and copied, never read as markup, and no link opens by itself. |
| MS-6 | **Pictures**: the small one the phone sent is shown; a click asks for the whole picture, film or sound and opens it in the Viewer. It is kept in the session's runtime folder and goes with the session. Any other file stays on the phone, and says so; an iPhone gives none of them. Sending a file by SMS is not offered: files go to a phone through Files (CN-9). |
| MS-7 | **Answering**: Return sends, Shift+Return starts a line. The message shows at once with the horizon line under it and “Sending…”, until the phone sends it back among its own: this is the only proof that it left. After 30 s without it: “Not confirmed by the phone”; refused at once: “Not sent”; the service did not answer: “Not confirmed by the phone” too, since it may have left. Both offer Send Again and Remove. One message that the phone sends back confirms one of ours, the oldest with the same words, and never one it had before. **A message that was not sent is kept** where it was written, a new one in New Message (“You, to Léa”), until it is sent again or removed; when it is not in view a notice says whose it is and where. **A conversation that cannot be answered from here** (a company's name for a number, a group on an iPhone) has a line that says so where the field is. |
| MS-8 | **New Message** (Ctrl+N): one recipient, a contact found by name or number, or a typed number, or an e-mail address on an iPhone. When there is a conversation with this number already, it opens instead. Several recipients: only in a conversation that exists; a new group is made on the phone. |
| MS-9 | **Drafts** stay in their conversation, on their phone, while the window is open, and go with it. Another conversation, another phone or a phone that leaves never shows one that was written elsewhere. |
| MS-10 | **New messages** arrive as the phone's notifications, answered there (CN-11); the window only follows. |
| MS-11 | **Call**: a button in the window's bar, and in File, for a conversation with one person who has a number, while the phone's calls come here (`docs/specs/connect.md` CN-26, ADR-0111). The call shows in the menu bar. |

## The window

860 × 600, at least 620 × 400 (`messages.*` tokens). The conversations in the sidebar (docs/design-system.md section 12.9: `SidebarPanel`,
`SidebarRow`), the thread on the window's paper, the field under it.

The form is Grassfield's: a thread reads as a journal. A line says who and when, and plates (`radius.group`) carry the words, the others' at
the start on the group fill, one's own at the end on the selection's neutral; a file has the same plate, and Increase Contrast outlines them all. No tail, no colour that tells a person or a kind of message
from another. The horizon line is the only sign of waiting (section 12.22).

Keyboard: Tab goes through the phone, the search, the conversations, the thread and the field; the arrows choose a conversation or
scroll the thread; Return in the list goes to the field. Ctrl+F searches, Ctrl+N writes, Ctrl+W closes. The global menu bar has File and
Edit. A screen reader hears a conversation as its people, its time and “unread”, a message as who, when, its state and its words.

## Parts

- `src/messagelogic`: what the service's answers become, pure functions.
- `src/messagesapp`: the questions to `grassfield-connect` (`Conversations`, `Conversation`, `People`, `Answer`, `WriteTo`, `MessageFile`,
  `SetPermission`, `SetTexts`; signals `Changed`, `MessagesChanged`), the messages on their way.
- `qml/Composer.qml`: the field, `Grassfield.Ui`'s `TextArea` (`docs/specs/ui.md`), and its button.
- `src/rowmodel`: the two lists, updated row by row.
- `src/messagesinstance.h`: one window per user, `org.grassfield.Messages`. A running Messages that says nothing for 2 s is not waited for (stability audit ST-A03, `apps/secondstart.h`): when it was started less than 20 s ago it is still starting and the launch leaves, its request queued; otherwise the launch shows a notification, "Messages is not answering" with how to stop it (Stop an App), and ends with status 1. It never opens a second window.
- The settings a window follows are read by Screenshot's reader (`apps/screenshot/src/appearance.h`).

## Security

- Everything shown comes from a phone, and a message from anybody: plain text everywhere; control and direction characters are removed from
  names and numbers; a thumbnail is decoded only when it is a JPEG or a PNG, 200 KB at most.
- The app has no network and no file of its own. It asks `grassfield-connect`, which answers only for a phone that is paired and allowed.
- A file is opened only by the Viewer, and only a picture, a film or a sound (the service refuses the others).
- The journal never has a name, a number or a word of a message.

## Tests

- `tests/unit/messages/tst_messagelogic.cpp`: the answers, the times, the runs, what a sent message becomes.
- `tests/unit/messages/tst_messagesapp.cpp`: the app against a stand-in service on a private bus.
- `tests/unit/tst_messages.qml`: the window, its states, keys and names.
- `tests/integration/connect_phone.sh`: the service with the real engine and a stand-in phone.

Not verified: a real phone's messages, Android or iPhone.
