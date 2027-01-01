# Privacy

What Grassfield sends, to whom, and what it keeps on your computer. Last changed on 1 January 2027, for version 1.0.0.

Grassfield has no account, no advertising, no usage statistics and no crash reports sent by themselves. It is free software: what is
written here can be checked in its source code.

Grassfield is published by Chapdel KAMGA. A question or a request about your data: contact@grassfield.site.

Whenever a program asks a server for something, that server sees your IP address. This is true of every line below that names a site.

## Sent without your asking

These are on when Grassfield is installed. Each can be turned off, except where it is said.

- **Updates.** Grassfield asks packages.grassfield.site which versions exist, every six hours and when you open the page. The address
  it asks for names your update channel and the type of your processor. During a staged release it also names one group out of twenty,
  drawn at random on your computer, which says when an update reaches you; that group cannot be turned off apart from the check. The
  lists of Arch Linux and Omarchy are asked for from the servers your system already uses. Off: Settings > General > Updates.
- **Album covers.** When a media player names a cover by a web address, Grassfield gets it from that site. Off: Settings > Privacy &
  Security > Album covers from the Internet.
- **The Store.** When you open it, it gets its list of apps from packages.grassfield.site and from your system's servers. `grassland`,
  the same in the terminal, gets that list from your system's servers too, once Flathub is on. An app's page gets its screenshots from
  the address the app gives, often another site. Off for the screenshots: the Store's settings.

packages.grassfield.site is served by Cloudflare, which may keep technical connection logs under its own rules. The program that answers
there keeps no log of its own.

## Sent only if you turn it on, or when you ask

- **Weather and World Clock**: the place, or your IP address when you gave no place, to wttr.in. So does José, once, each time you ask her for the weather, with the place you said or the one of the Weather widget, and at no other time.
- **Picture of the day**: Wikimedia Commons or NASA see which picture is asked for.
- **Search the web**: the words you typed, to your browser's search engine, or to DuckDuckGo when it names none.
- **Ask José, with Claude or Codex**: once you chose it in Settings > José, and until you choose another there, everything you ask her: the words you typed, to Anthropic or OpenAI, through the program of that company installed on your computer
  and your own account there. The earlier questions of the same conversation go with them, with their answers, when they went to that same
  company. A text you give her with a question goes only after she showed it to you whole. When you
  tell her to do something, your sentence goes with the list of what she can do, and nothing of your computer. That program adds facts
  about your system and a number that identifies your installation. Nothing goes there before you choose that service in
  Settings: as installed, José answers on your computer, and she never goes from it to a service by herself. Her panel and Search say “Over the internet” while a service answers. Your memos, messages and notifications, a picture of the screen,
  your day and the menus of your apps never go there, whatever you chose. Their own privacy rules apply.
- **Ask José, with Ollama**: it stays on your computer. If another program of yours answers in Ollama's place, such as an SSH tunnel to another
  computer, the question goes through it: José then names that program before you ask.
- **Agent Usage**: every fifteen minutes, Omarchy's own program asks each AI service you use what is left of your subscription. To do so it
  reads the sign-ins and keys these services' tools keep on your computer, and sends each to its own service.
- **Agents**: what an agent you connect reads of your session goes to the company that runs its model.
- **Flathub**: the names of the apps you look at or have installed from there. **The AUR**: the words you search for, and the names of the
  packages you installed from outside the repositories.
- **Backups**: your files, encrypted, to the place you chose.
- **Agenda**: your user name and password to the calendar server you added (for iCloud, also to the numbered server it sends to), or the
  address you gave to the site that has it, every half hour while there is an account, and when you ask. The site of an address may send to
  another one: it is followed on the internet, never to an address of a network your computer is on. If your computer uses a proxy, the
  proxy is what finds where a site's name leads. Nothing in your calendars is changed.
- **Wireless Display**: the picture of the display you chose, to the television you chose, over your local network and nowhere else, until
  you disconnect. With Google Cast, all the sound of your computer goes there too, whatever app plays it, calls included; with AirPlay the
  sound stays on your computer. While its panel is open, your network is asked which televisions are there. With AirPlay, the television is
  told the name of your computer, whether or not it asks for a code; when it does, the program that speaks to it keeps the pairing on your
  computer.
- **Reply in WhatsApp Web or Messenger**: opens that site; the address for WhatsApp holds your contact's phone number.
- **Firmware updates and network checks**: the services your system uses for them (fwupd's servers, ping.archlinux.org).
- **The install script**: packages.grassfield.site and keys.openpgp.org, for the signing key.

## Kept on your computer

Nothing in this list is sent to Grassfield. These files belong to your user account; Grassfield does not encrypt them itself.

- **What José does by herself**: a timer, a reminder, a task, a sum, your day, what you missed, the place of a setting. She reads your sentence by rules, on this computer: no model and no service gets it, and your agenda, your tasks and your
  notifications are read where they are. A timer, a reminder or a task is kept as when you make it yourself.
- **What you tell José to keep** ("remember that my sister is called Awa"): these sentences, and no others, in a file that only your account reads and that is not encrypted. She refuses a password, a PIN, a card number and a key when she recognises them: what does not say that it is a secret is kept like the rest.
  They go with your questions to a model of this computer, never to a service on the internet. Settings > José shows all of them, and forgets one or all. If that file could not be read one day, it is set aside beside it (`jose-kept.json.bak`), and deleted once nothing is kept any more.
- **What you say to José**: never on the disk, apart from what you tell her to keep. The conversation stays in memory until you start a new one or your session ends. A note under her symbol can show the first words of your question once its answer is ready: in memory too, never on the locked screen.
- **The text you selected**: read when you press José's key, or one of her buttons beside the text in Memos, Messages and Viewer, and at no other time. It stays in memory. Nothing of it goes to a model before you
  press a button or ask a question; a service on the internet gets it only once José has shown you the whole of it and you have chosen Send. Settings > José turns the buttons off. A text that a password manager marks as secret is not read, and nothing is read while a password manager
  that Grassfield knows is in front. If one was in front since she last read a selection, the next text she finds may come from it: she does not take it by herself, and it goes only to a model of this computer.
- **Ask José… in Files, Viewer, Terminal and Memos**: gives her the file or the text you selected. So does a file you drop on her, or choose for her. With nothing selected, she gets the whole memo in Memos, what the last command said in
  Terminal, and the file that is open in Viewer. Her panel says what she got, and nothing leaves before you ask. A file is read on this computer; its name and its place are given to no model.
  A text she gets while Memos or Messages is in front goes only to a model of this computer, and that stays true when she sees the same text again over another app. **What she cannot know**: where
  a text was selected. If you select one in Memos or Messages, then open her for the first time over another app, it is a text like any other: a service you chose can get it, once she showed it to you whole and you chose Send.
- **The menus of the app in front**: when you tell José to do something she has no action for, the names in those menus, which can include your documents', go with your sentence to the model of this computer, and only to it.
  They never go to a service on the internet, nor through another program. Nothing of them is kept.
- **A message you ask José to write**: she looks for the person in the contacts your phone gave, and shows the message with the number. It leaves only when you press Send: your phone sends it, as from Messages. No model and no service gets it, and José
  keeps nothing of it once the conversation is over.
- **A memo you ask José to write**: goes from her to Memos on this computer, and is kept there like any other.
- **A command you keep**: its name, what it does, and the time or the display it waits for when it runs by itself. No model is asked when it runs.
- **Your memos, messages and notifications**: José looks through them only if you allow it, one switch for each, off at first, and only when you choose My Things in her panel. They are read on this computer, at that moment. The passages that
  hold the words of your question are shown, and go with it to the model of this computer, never to a service on the internet. Nothing of them is written on the disk. The passages that went with a question stay in
  the conversation, in memory, until you choose New Conversation or your session ends, even once you turned the switch off.
- **An answer read aloud**: off at first. The voice is one of this computer, and nothing of the answer leaves it for that.
- **Your voice**: Grassfield does not hear it. While you hold José's key, the dictation tool you chose listens and writes. What she knows how to do by herself, such as a timer, is done as you let go: the weather is asked for then, over the internet, and a site you name opens in your browser. Any other sentence waits for Return and goes nowhere before. Where that tool sends
  what it hears is written in its own rules. When José's panel closes before the words are there, or you press Escape as they are written, that tool is told to drop them. Voxtype (its
  recent versions) and Hex can, Hex while you still hold the key; another one may still write them where the keyboard is by then.
- **Notifications**: the last 200, for seven days at most, with their text. The text of notifications that come from your phone is never
  written: only the app, the phone's name and the time. Settings > Notifications sets a day, or nothing at all.
- **Clipboard history**: off at first. When you turn it on it stays in memory, unless you choose to keep it on the disk. What you pin is always
  on the disk, until you remove it. Copies that a password manager marks as secret are never recorded.
- **Memos**: their text, until you delete them.
- **Passwords**: the app shows and changes those your browser Sanaga and your network places keep in the Vault, which your session's password encrypts, unless your computer's keyring has none, as Omarchy sets it up: then the Vault is not encrypted. It keeps
  no copy, and sends nothing: it asks nobody whether one has leaked. A file you export holds your passwords in clear, until you delete it; so does the file you
  import, with the keys of your one-time codes if it has them, which the app offers to move to Trash. The keys of your one-time codes are in the Vault too: the app sends them
  nowhere and writes them in no file, neither the one you export nor the one between your devices. Like your passwords, they are in the backups you make, inside the Vault, as it is: encrypted or not. What you add one from still holds its key: a picture you choose is read
  here, and the app offers to move it to Trash once the code is added; a picture you paste stays in the clipboard, and in its history if that is on, until you delete it there. If you turn on "Between Devices" (off at first), a KeePass file in the folder you choose holds the passwords of
  your websites too, encrypted with a password you choose. Grassfield sends it nowhere: the program that carries that folder does, and whoever gets the file can
  open it with its password only. Its password stays in the Vault. The app remembers where the file and the copies beside it are, when things changed and which
  entries have a password with a "\" or a space at its start in a Vault without a password, which changes those, or another user name there than in the file, without a user name, a site or a password, and keeps the encrypted file as it was before its last change. Turned off, those go, and the file stays until you delete it.
- **Terminal**: the folders and the tab names of its open windows, to bring them back; a window you close leaves nothing. The text of the
  panes, only once you turn on "Bring back the text too" in Terminal's settings (off at first).
- **Profiles and work groups**: what each profile changes, and the name of the Wi-Fi network that starts one when you chose it; the kind of work you gave
  an app. The camera, the network and your meetings only start a profile that you set so, and nothing is written about when.
- **Search**: the results you chose, to put them first. Settings > Search deletes them.
- **Backups**: the places you chose, the folders left out, how the last backups went, the names of the files that could not be read or did not
  come back (100 at most), and where the recovery sheet is while it is still on this computer. The keys are in the Vault only.
- **Agenda**: the accounts you added, and for the calendars you show, each event's title, place, times, your own answer and the meeting's address,
  from a week ago to two months ahead. Not its description, nor the other people's addresses. The passwords and the secret addresses are in the
  Vault only. Removing the account deletes them all; Settings says so if the Vault stays closed and still holds one.
- **Tasks**: their words, their day and when you added or ticked them, until you delete them; a ticked task goes the next day.
- **Your Day**: when you were last told, whether you folded it, and which events you were reminded of, by a number and an hour, without their title. When
  you press Sum Up in Search, the text of your day goes to the model of this computer, by the way the button names; it is not kept.
- **Passkeys** (off at first): for each one, its private key, the site, and the identifier and the names the site gave your account. They are in
  the Vault only, never in a file of Grassfield's, and leave this computer only inside a backup you make. A site receives what your browser
  asks for: the public half of the key, then a signature each time you say yes and prove that it is you. It also learns that Grassfield keeps
  the passkey, by a number that is the same for everyone.
- **Your phone** (Grassfield Connect, off at first): your contacts, while messages are allowed. To name your calls, and to find whom to call
  when you type in Search, they are also read over Bluetooth if you allow it on the phone; those stay in memory and go when the phone does.
  A call you place from here is placed by your phone; whom you call is written nowhere here. Connect opens ports to the private networks you
  are on, and shows your computer's name to devices nearby. A device you pair receives your computer's battery level and, unless you turn it
  off, what is playing; and, once you allow each, what you copy, the text of this computer's notifications, and, for another Grassfield
  computer, the names of your open desktops, apps and documents. "Continue on" asks the browser for the page's address, at that moment only,
  and sends it to the device you chose; it is written nowhere here. A browser that answers too late leaves it on the clipboard, as something
  you copied. The page of a private window does not leave when the browser says that it is one: Chromium, Firefox and Sanaga do, others do
  not.
- **Your phone as a camera or a scanner**: while you use it, and only then, this computer shows a page to the one phone of your network that
  has its code, and receives its pictures, encrypted, without the internet. The camera's go to your apps and are written nowhere. The
  documents you send are written in Downloads, the photos without the place, the date and the other words your phone adds to them. This
  computer keeps the certificates it made for its last twelve addresses, each good for a year. While the page is there, anyone on the same
  network can see that it is, and read the certificate of that address: it holds that address, and names neither you nor this computer.
- **Diagnostic report**: written only when you ask, in Downloads. Names, addresses and secrets are removed from it as far as a program can
  find them: read it before you share it.
- **What you made for Search**: your own commands, links and text replacements, with the names you gave them, until you delete them.
- **Small copies of the pictures on the screen**: the session draws app icons, album covers and the previews of your files from small
  copies it makes itself (256 pixels at most), so that no app can make it read a file of its choosing. They are in your cache folder
  (`~/.cache/grassfield`), 128 MiB at most, and are deleted each time the session starts.

## Your choices

You can turn off each service in Settings, and delete each kept item there or with its file. Grassfield holds no file about you: the one trace
it can leave with the project is a line in the connection logs of the server of the packages. Write to contact@grassfield.site to ask
about it, or to have a message you sent us deleted.

When this page changes, its date changes, and the change is in the public history of the project.
