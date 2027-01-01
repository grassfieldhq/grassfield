import QtQuick
import Quickshell.Io
import "Weather.js" as Weather

// One request to the weather service (docs/specs/widgets.md). Its address holds a place, so curl reads it on its standard input: the arguments of a process are read by every other one.
Process {
    id: root

    property string input: ""

    // False for an address that is none of the service's: nothing runs.
    function ask(url: string, seconds: int, maxBytes: int): bool {
        const args = Weather.fetchArgs(url, seconds, maxBytes);
        if (args === null)
            return false;
        root.input = Weather.fetchInput(url);
        root.command = args;
        root.stdinEnabled = true;
        root.running = true;
        return true;
    }

    onStarted: {
        root.write(root.input);
        root.input = "";
        root.stdinEnabled = false;
    }
}
