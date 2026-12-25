// The layouts during a drag (docs/specs/tiling.md TL39, TL40; ADR-0079 section 2.4): core/DragLayouts.hpp.

#include <gtest/gtest.h>

#include "core/DragLayouts.hpp"
#include "core/Protocol.hpp"

#include <string>
#include <vector>

using namespace gf::tiling;

namespace {
    const Rect kWork{100, 40, 1200, 800}; // a work area that starts at neither 0

    // The person's layouts of a test: they are global in the core.
    class DragLayouts : public ::testing::Test {
      protected:
        void SetUp() override {
            // user-1: a wide left zone over two rows on the right; user-2: a pinwheel, no two of its zones make a rectangle.
            setUserLayouts({Layout{.id = "user-1", .zones = {Zone{0, 0, 48, 120}, Zone{48, 0, 72, 60}, Zone{48, 60, 72, 60}}},
                            Layout{.id = "user-2", .zones = {Zone{0, 0, 80, 40}, Zone{80, 0, 40, 80}, Zone{40, 80, 80, 40}, Zone{0, 40, 40, 80}, Zone{40, 40, 40, 40}}}});
        }
        void TearDown() override {
            setUserLayouts({});
        }
    };

    const Layout& layout(std::string_view id) {
        return *layoutById(id);
    }
}

TEST_F(DragLayouts, AZoneSetIsOneZoneOrARectangle) {
    const auto& mixed = layout("user-1");
    EXPECT_EQ(zoneUnion(mixed, 0b001), (Zone{0, 0, 48, 120}));
    EXPECT_EQ(zoneUnion(mixed, 0b110), (Zone{48, 0, 72, 120}));
    EXPECT_EQ(zoneUnion(mixed, 0b111), (Zone{0, 0, 120, 120}));
    EXPECT_FALSE(zoneUnion(mixed, 0b011).has_value()) << "an L";
    EXPECT_FALSE(zoneUnion(mixed, 0).has_value());
    EXPECT_FALSE(zoneUnion(mixed, 0b1000).has_value()) << "a zone it has not";
    EXPECT_FALSE(zoneUnion(layout("quarters"), 0b1001).has_value()) << "two quarters across";

    const auto one = placementOf("user-1", 0b010);
    EXPECT_EQ(one.zone, 1);
    EXPECT_EQ(one.zones, 0) << "one zone is written as before";
    const auto two = placementOf("user-1", 0b110);
    EXPECT_EQ(two.zone, 1);
    EXPECT_EQ(two.zones, 0b110);
    EXPECT_EQ(zoneSet(one), 0b010);
    EXPECT_EQ(zoneSet(two), 0b110);
    EXPECT_EQ(zoneSet(Placement{.place = Place::Left, .layout = {}}), 0);
    EXPECT_EQ(zoneIn(mixed, two), (Zone{48, 0, 72, 120}));
    EXPECT_FALSE(zoneIn(mixed, Placement{.place = Place::Left, .layout = {}}).has_value());
}

TEST_F(DragLayouts, ThePointerTakesTheZoneItIsIn) {
    const auto& mixed = layout("user-1");
    // The left zone ends at 100 + 480; the rows meet at 40 + 400.
    EXPECT_EQ(zonesAt(300, 440, mixed, kWork), 0b001);
    EXPECT_EQ(zonesAt(900, 200, mixed, kWork), 0b010);
    EXPECT_EQ(zonesAt(900, 700, mixed, kWork), 0b100);
    EXPECT_EQ(zonesAt(0, 0, mixed, kWork), 0b001) << "outside the work area: the nearest one";
    EXPECT_EQ(zonesAt(5000, 5000, mixed, kWork), 0b100);
    EXPECT_EQ(zonesAt(100, 40, Layout{}, kWork), 0);
    EXPECT_EQ(zonesAt(100, 40, mixed, Rect{}), 0);
}

TEST_F(DragLayouts, NearABoundaryBothZonesWhenTheyMakeARectangle) {
    const auto& mixed = layout("user-1");
    EXPECT_EQ(zonesAt(900, 440 - kZoneSpanBand, mixed, kWork), 0b110) << "the two rows";
    EXPECT_EQ(zonesAt(900, 440 + kZoneSpanBand, mixed, kWork), 0b110);
    EXPECT_EQ(zonesAt(900, 440 - kZoneSpanBand - 1, mixed, kWork), 0b010) << "one pixel further: its own middle";
    EXPECT_EQ(zonesAt(580 + 4, 200, mixed, kWork), 0b010) << "the left zone and the top row make no rectangle: the one under the pointer";
    EXPECT_EQ(zonesAt(580 - 4, 440, mixed, kWork), 0b111) << "where the three meet: the whole area";

    const auto& quarters = layout("quarters"); // 0 1 over 2 3
    EXPECT_EQ(zonesAt(700, 100, quarters, kWork), 0b0011);
    EXPECT_EQ(zonesAt(300, 440, quarters, kWork), 0b0101);
    EXPECT_EQ(zonesAt(700, 440, quarters, kWork), 0b1111) << "the middle: all four";

    // In a pinwheel no neighbour makes a rectangle: always one zone.
    const auto& pinwheel = layout("user-2");
    for (int dx = 0; dx < static_cast<int>(kWork.w); dx += 7) {
        for (int dy = 0; dy < static_cast<int>(kWork.h); dy += 7) {
            const double x = kWork.x + dx, y = kWork.y + dy;
            const auto   set = zonesAt(x, y, pinwheel, kWork);
            EXPECT_EQ(std::popcount(set), 1) << x << ", " << y;
        }
    }
}

// Whatever the pointer does, the zones are a set the window can take, and the zone under the pointer is one of them.
TEST_F(DragLayouts, EveryPointOfEveryLayoutGivesARectangle) {
    std::vector<Layout> all(catalogue().begin(), catalogue().end());
    all.insert(all.end(), userLayouts().begin(), userLayouts().end());
    for (const auto& l : all) {
        for (int dx = -20; dx < static_cast<int>(kWork.w) + 20; dx += 11) {
            for (int dy = -20; dy < static_cast<int>(kWork.h) + 20; dy += 11) {
                const double x = kWork.x + dx, y = kWork.y + dy;
                const auto   set = zonesAt(x, y, l, kWork);
                ASSERT_TRUE(zoneUnion(l, set).has_value()) << l.id << " " << x << ", " << y;
                ASSERT_NE(set & zonesAt(x, y, l, kWork, 0), 0) << l.id;
            }
        }
    }
}

TEST_F(DragLayouts, AWindowOnTwoZonesHoldsBoth) {
    CTileBook book;
    book.placed(1, Rect{0, 0, 10, 10}, Rect{0, 0, 10, 10}, 0, placementOf("user-1", 0b110), "DP-1", 1, 0);
    const auto held = zonesHeld(book.records(), *book.find(1));
    EXPECT_EQ(held, (std::vector<int>{1, 2}));
    EXPECT_EQ(emptyZones(layout("user-1"), held), (std::vector<int>{0}));

    // Its layout changes: placed again while its zones still make a rectangle, else left where it is.
    const std::vector<Layout> before(userLayouts().begin(), userLayouts().end());
    auto                      now = before;
    now[0].zones                  = {Zone{0, 0, 60, 120}, Zone{60, 0, 60, 60}, Zone{60, 60, 60, 60}};
    EXPECT_EQ(layoutChange(book.find(1)->where, before, now), LayoutChange::Relay);
    now[0].zones = {Zone{0, 0, 60, 60}, Zone{60, 0, 60, 60}, Zone{0, 60, 120, 60}};
    EXPECT_EQ(layoutChange(book.find(1)->where, before, now), LayoutChange::Free) << "no rectangle any more";
    now[0].zones = {Zone{0, 0, 60, 120}, Zone{60, 0, 60, 120}};
    EXPECT_EQ(layoutChange(book.find(1)->where, before, now), LayoutChange::Free) << "one of its zones is gone";

    // The reply names them all; a window in one zone is written as before.
    book.placed(2, Rect{0, 0, 10, 10}, Rect{0, 0, 10, 10}, 0, placementOf("user-1", 0b001), "DP-1", 1, 0);
    StateOutput out{.name = "DP-1", .area = kWork, .outputClass = OutputClass::Small, .grid = 1, .windows = {}};
    for (const auto& r : book.records())
        out.windows.push_back(&r);
    const std::vector<StateOutput> outputs{out};
    const auto                     json = stateJson(3, outputs);
    EXPECT_NE(json.find(R"("layout":"user-1","zone":1,"zones":[1,2],"sides":"")"), std::string::npos) << json;
    EXPECT_NE(json.find(R"("layout":"user-1","zone":0,"sides":"")"), std::string::npos) << json;
}

// TL29, TL39: the window released beside those tiled in the same layout there joins them, unless its zones are taken.
TEST_F(DragLayouts, ADroppedWindowJoinsTheLayoutItCompletes) {
    CTileBook  book;
    const Rect box{0, 0, 10, 10};
    EXPECT_FALSE(layoutMate(book.records(), placementOf("user-1", 0b001), "DP-1", 1, 9).has_value());
    book.placed(1, box, box, 0, placementOf("user-1", 0b110), "DP-1", 1, 0);
    EXPECT_EQ(layoutMate(book.records(), placementOf("user-1", 0b001), "DP-1", 1, 9), 1U);
    EXPECT_FALSE(layoutMate(book.records(), placementOf("user-1", 0b010), "DP-1", 1, 9).has_value()) << "one of its zones is held";
    EXPECT_FALSE(layoutMate(book.records(), placementOf("user-1", 0b001), "DP-1", 2, 9).has_value()) << "another Desktop";
    EXPECT_FALSE(layoutMate(book.records(), placementOf("user-1", 0b001), "eDP-1", 1, 9).has_value()) << "another output";
    EXPECT_FALSE(layoutMate(book.records(), placementOf("thirds", 0b001), "DP-1", 1, 9).has_value()) << "another layout";
    EXPECT_FALSE(layoutMate(book.records(), placementOf("user-1", 0b001), "DP-1", 1, 1).has_value()) << "itself";
    const std::vector<uint64_t> away{1};
    EXPECT_FALSE(layoutMate(book.records(), placementOf("user-1", 0b001), "DP-1", 1, 9, away).has_value()) << "in an inactive stage";
    // A member of its group holds the zone: the instance is full there, though the member asked first does not hold it.
    const auto group = book.joinGroup(1);
    book.placed(2, box, box, 0, placementOf("user-1", 0b001), "DP-1", 1, group);
    EXPECT_FALSE(layoutMate(book.records(), placementOf("user-1", 0b001), "DP-1", 1, 9).has_value());
    book.suspend(1);
    book.suspend(2);
    EXPECT_FALSE(layoutMate(book.records(), placementOf("user-1", 0b001), "DP-1", 1, 9).has_value()) << "minimized: nothing to stand beside";
}

TEST_F(DragLayouts, TheActiveLayoutsAreReadStrictly) {
    const auto set = parseActiveLayouts(R"({"outputs":[{"name":"DP-1","layout":"thirds"},{"later":[1],"layout":"user-9","name":"eDP-1"}]})");
    ASSERT_TRUE(set.has_value()) << set.error();
    ASSERT_EQ(set->size(), 2U);
    EXPECT_EQ((*set)[0], (ActiveLayout{"DP-1", "thirds"}));
    EXPECT_EQ((*set)[1], (ActiveLayout{"eDP-1", "user-9"})) << "a layout that is not there yet is kept";
    EXPECT_TRUE(parseActiveLayouts(R"({"outputs":[]})").has_value());
    for (const auto* bad : {"", "[]", "{}", R"({"outputs":{}})", R"({"outputs":[{"name":"DP-1"}]})", R"({"outputs":[{"layout":"thirds"}]})",
                            R"({"outputs":[{"name":"DP 1","layout":"thirds"}]})", R"({"outputs":[{"name":"DP-1","layout":"Thirds"}]})",
                            R"({"outputs":[{"name":"DP-1","layout":""}]})", R"({"outputs":[{"name":"DP-1","layout":"thirds"},{"name":"DP-1","layout":"quarters"}]})",
                            R"({"outputs":[{"name":"DP-1","name":"DP-2","layout":"thirds"}]})", R"({"outputs":[]} x)", R"({"outputs":[],"outputs":[]})"})
        EXPECT_FALSE(parseActiveLayouts(bad).has_value()) << bad;
    std::string many = R"({"outputs":[)";
    for (size_t i = 0; i <= kMaxActiveOutputs; ++i)
        many += std::string{i == 0 ? "" : ","} + R"({"name":"DP-)" + std::to_string(i) + R"(","layout":"thirds"})";
    EXPECT_FALSE(parseActiveLayouts(many + "]}").has_value());
    EXPECT_FALSE(parseActiveLayouts(std::string(kMaxActiveBytes + 1, ' ')).has_value());

    EXPECT_EQ(activeLayoutOf(*set, "DP-1", OutputClass::Small).id, "thirds");
    EXPECT_EQ(activeLayoutOf(*set, "eDP-1", OutputClass::Small).id, layoutsFor(OutputClass::Small).front()) << "a layout that does not exist: the first of the class";
    EXPECT_EQ(activeLayoutOf(*set, "HDMI-1", OutputClass::Portrait).id, layoutsFor(OutputClass::Portrait).front());
}

TEST(LayoutStrip, ItComesDownOnlyWhereNoPlaceIs) {
    EXPECT_TRUE(inStripBand(30, 28, std::nullopt));
    EXPECT_TRUE(inStripBand(28 + kStripBand - 1, 28, std::nullopt));
    EXPECT_FALSE(inStripBand(28 + kStripBand, 28, std::nullopt));
    EXPECT_FALSE(inStripBand(10, 28, Place::Fill)) << "the menu bar fills the screen at once";
    EXPECT_TRUE(inStripBand(10, 28, std::nullopt)) << "the menu bar with its own gesture off";
    EXPECT_FALSE(inStripBand(60, 28, Place::TopLeft)) << "the corner of a side edge";
}

TEST(LayoutStrip, ItWaitsForThePointerToRestAndGoesWhenItLeaves) {
    CStripDwell d;
    EXPECT_FALSE(d.update("DP-1", false, false, 0));
    EXPECT_FALSE(d.remaining(0).has_value());
    EXPECT_FALSE(d.update("DP-1", true, false, 1000));
    EXPECT_EQ(d.remaining(1000), kPreviewDelay);
    EXPECT_FALSE(d.update("DP-1", false, false, 1100)) << "a plain move across the top";
    EXPECT_FALSE(d.update("DP-1", true, false, 1200));
    EXPECT_FALSE(d.update("DP-1", true, false, 1200 + kPreviewDelay - 1));
    EXPECT_TRUE(d.update("DP-1", true, false, 1200 + kPreviewDelay));
    EXPECT_FALSE(d.remaining(5000).has_value());
    EXPECT_TRUE(d.update("DP-1", false, true, 6000)) << "on the strip, below the band";
    EXPECT_FALSE(d.update("DP-1", false, false, 6001)) << "left";
    EXPECT_FALSE(d.update("DP-1", true, false, 6002)) << "back: the delay again";
    EXPECT_TRUE(d.update("DP-1", true, false, 6002 + kPreviewDelay));
    EXPECT_FALSE(d.update("eDP-1", true, false, 9000)) << "another output starts over";
    EXPECT_EQ(d.remaining(9000), kPreviewDelay);
    EXPECT_EQ(d.output(), "eDP-1");
    EXPECT_FALSE(d.update("", true, true, 20000)) << "off every output";
}

TEST(LayoutStrip, EscKeepsItUpUntilThePointerLeftTheBand) {
    CStripDwell d;
    d.update("DP-1", true, false, 0);
    ASSERT_TRUE(d.update("DP-1", true, false, kPreviewDelay));
    d.dismiss();
    EXPECT_FALSE(d.open());
    EXPECT_FALSE(d.update("DP-1", true, false, 10000));
    EXPECT_FALSE(d.remaining(10000).has_value());
    EXPECT_FALSE(d.update("DP-1", false, false, 10001));
    EXPECT_FALSE(d.update("DP-1", true, false, 10002));
    EXPECT_TRUE(d.update("DP-1", true, false, 10002 + kPreviewDelay));
    d.reset();
    EXPECT_FALSE(d.open());
    EXPECT_FALSE(d.remaining(20000).has_value());
}

TEST_F(DragLayouts, TheStripsBoxesAreReadStrictly) {
    const auto strip = parseStrip(R"({"output":"DP-1","box":[400,36,600,96],"layouts":[{"layout":"user-1","box":[412,48,96,72]},{"box":[520,48,96,72],"layout":"quarters"}]})");
    ASSERT_TRUE(strip.has_value()) << strip.error();
    EXPECT_EQ(strip->output, "DP-1");
    ASSERT_EQ(strip->layouts.size(), 2U);

    const auto at = [&strip](double x, double y) { return stripZoneAt(*strip, x, y).value_or(Placement{}); }; // none: no layout, zone -1
    EXPECT_EQ(at(413, 49).layout, "user-1");
    EXPECT_EQ(at(413, 49).zone, 0);
    EXPECT_EQ(at(500, 60).zone, 1);
    EXPECT_EQ(at(500, 119).zone, 2);
    EXPECT_EQ(at(500, 84).layout, "user-1");
    EXPECT_EQ(at(500, 84).zones, 0) << "never two zones in a miniature";
    EXPECT_EQ(at(521, 119).layout, "quarters");
    EXPECT_EQ(at(521, 119).zone, 2);
    EXPECT_FALSE(stripZoneAt(*strip, 512, 60).has_value()) << "between two";
    EXPECT_FALSE(stripZoneAt(*strip, 450, 40).has_value()) << "the strip's edge";
    EXPECT_FALSE(stripZoneAt(*strip, 450, 120).has_value()) << "the first pixel under a miniature";

    for (const auto* bad :
         {"", "{}", R"({"output":"DP-1","box":[400,36,600,96]})", R"({"output":"DP-1","layouts":[{"layout":"quarters","box":[412,48,96,72]}]})",
          R"({"box":[400,36,600,96],"layouts":[{"layout":"quarters","box":[412,48,96,72]}]})", R"({"output":"DP-1","box":[400,36,600,96],"layouts":[]})",
          R"({"output":"DP-1","box":[400,36,600,96],"layouts":[{"layout":"nope","box":[412,48,96,72]}]})",
          R"({"output":"DP-1","box":[400,36,600,96],"layouts":[{"layout":"quarters","box":[412,48,96]}]})",
          R"({"output":"DP-1","box":[400,36,600,96],"layouts":[{"layout":"quarters","box":[412,48,96,0]}]})",
          R"({"output":"DP-1","box":[400,36,600,96],"layouts":[{"layout":"quarters","box":[390,48,96,72]}]})",
          R"({"output":"DP-1","box":[400,36,600,96],"layouts":[{"layout":"quarters","box":[412,48,1e999,72]}]})",
          R"({"output":"DP-1","box":[400,36,600,1e9],"layouts":[{"layout":"quarters","box":[412,48,96,72]}]})",
          R"({"output":"DP-1","box":[400,36,600,96],"layouts":[{"layout":"quarters","box":[412,48,96,72]},{"layout":"quarters","box":[520,48,96,72]}]})",
          R"({"output":"DP 1","box":[400,36,600,96],"layouts":[{"layout":"quarters","box":[412,48,96,72]}]})"})
        EXPECT_FALSE(parseStrip(bad).has_value()) << bad;
    EXPECT_FALSE(parseStrip(std::string(kMaxStripBytes + 1, ' ')).has_value());
}

TEST_F(DragLayouts, TheStripEventIsBounded) {
    EXPECT_EQ(layoutStripJson(StripState::Open, 0x5a, "DP-1", placementOf("user-1", 0b100), std::vector<std::string>{"0,0,6,12"}),
              R"({"v":"gfc/1","type":"layout-strip","state":"open","address":"5a","output":"DP-1","layout":"user-1","zone":2,"unfitZones":["0,0,6,12"]})");
    EXPECT_EQ(layoutStripJson(StripState::Open, 0x5a, "DP-1"),
              R"({"v":"gfc/1","type":"layout-strip","state":"open","address":"5a","output":"DP-1","layout":"","zone":-1,"unfitZones":[]})");
    EXPECT_EQ(layoutStripJson(StripState::Closed), R"({"v":"gfc/1","type":"layout-strip","state":"closed"})");
    // Every zone of the catalogue refused, the longest output name and layout: still one event.
    Constraints huge;
    huge.minW = huge.minH = 100000;
    const auto unfit = unfitZones(huge, Area{.box = kWork, .margin = 8, .grid = {}});
    EXPECT_FALSE(unfit.empty());
    EXPECT_LE(layoutStripJson(StripState::Open, ~0ULL, std::string(kMaxOutputName, 'x'), Placement{.place = std::nullopt, .layout = std::string(kMaxLayoutId, 'x'), .zone = 7}, unfit).size(),
              gf::gfc::kMaxEventBytes);
}
