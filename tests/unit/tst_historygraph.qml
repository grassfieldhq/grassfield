import QtQuick
import QtTest
import Grassfield.Ui

// HistoryGraph (the System Stats item and popover, docs/specs/menubar.md item 6): the newest sample at the right edge,
// `capacity` samples across the width, values over `maximum` clamped into the graph, and nothing drawn without two samples.
TestCase {
    name: "HistoryGraph"
    when: windowShown

    HistoryGraph {
        id: graph
        width: 100
        height: 20
        capacity: 11
    }

    function init() {
        graph.maximum = 1;
        graph.values = [];
    }

    function test_newestAtTheRightEdge() {
        graph.values = [0, 0.5, 1];
        const p = graph.points;
        compare(p.length, 3);
        compare(p[2].x, 100);
        compare(p[1].x, 90);
        compare(p[0].x, 80);
        compare(p[2].y, graph.inset, "a full sample reaches the top, inside the stroke");
        compare(p[0].y, 20 - graph.inset, "an empty one rests on the floor");
    }

    function test_onlyTheLastCapacitySamples() {
        const v = [];
        for (let i = 0; i < 30; i++)
            v.push(i / 30);
        graph.values = v;
        compare(graph.points.length, 11);
        compare(graph.points[0].x, 0);
    }

    function test_clampedToTheGraph() {
        graph.maximum = 10;
        graph.values = [-5, 50, NaN];
        const p = graph.points;
        compare(p[0].y, 20 - graph.inset);
        compare(p[1].y, graph.inset);
        compare(p[2].y, 20 - graph.inset, "an unknown sample draws as none");
    }

    function test_nothingWithoutTwoSamples() {
        graph.values = [0.5];
        compare(graph.points.length, 0);
        graph.values = [0.5, 0.5];
        graph.maximum = 0;
        compare(graph.points.length, 0);
    }
}
