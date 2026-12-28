# Cartwise for iPhone

Cartwise is an offline grocery list and budget tracker for iPhone. It follows the Android shopping flow with native SwiftUI controls, light and dark appearance, and integer-cent USD amounts. Each successful edit is written to local storage so a trip can resume after relaunch.

## Run in Xcode

1. Open `Cartwise.xcodeproj` in Xcode 26 or later with its iOS platform installed.
2. Select the **Cartwise** scheme and an iPhone simulator, then choose **Product → Run**.
3. To run on a physical iPhone, choose your Apple Account team in **Cartwise target → Signing & Capabilities** and select your connected iPhone as the run destination. Apple Developer Program membership is needed when you distribute through TestFlight or the App Store.

The app targets iOS 17 and newer and uses `app.cartwise.grocery` as its iOS bundle identifier. Verify the identifier is available for your Apple team before registering it in App Store Connect.

## Verify the shopping flow

1. Start a trip with a $100 budget.
2. Add two items at $4.99 each and another item at $12.50. The cart subtotal should be $22.48 and the remaining budget $77.52.
3. Remove the $12.50 item, then tap **Undo** and verify that the subtotal returns to $22.48.
4. Relaunch and verify that the active trip is restored. Finish with an actual checkout total and open **History** to see that amount alongside the estimate and item details.
5. Start a trip for the same store again. Check that the saved list is prefilled with named items and blank prices. Use **Start another trip** from the Shop menu, then resume your original trip under **Paused trips**.
6. Open a completed trip in **History** and use **Edit trip** to correct its receipt total or date. The selected month’s total includes receipt totals plus estimated subtotals for trips without one. Use the sort menu to change the day and trip order.

Run the Swift core tests from this directory with `swift test --disable-xctest`. They cover price entry, checkout, saved lists, paused trips, month and date grouping, history edits, and upgrades from the original storage format.

## Prepare a TestFlight build

1. Set your Apple distribution team and register the matching bundle identifier.
2. Create the iOS app record in App Store Connect.
3. In Xcode, select a generic iOS device destination, choose **Product → Archive**, then upload the archive in Organizer.
4. In App Store Connect, configure TestFlight and add a tester group.

Before submitting for App Review, update the linked Cartwise privacy webpage to describe iPhone data storage, backup, and deletion. The app already has an in-app privacy explanation and links to the existing public Cartwise policy. Capture screenshots from the iOS build for the Apple listing.
