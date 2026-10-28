import SwiftUI

struct InfoSection: Identifiable {
    let id = UUID()
    let title: String
    let body: String
}

struct InfoPage: View {
    let title: String
    let intro: String?
    let sections: [InfoSection]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                if let intro { Text(intro).foregroundStyle(Theme.muted) }
                ForEach(sections) { s in
                    VStack(alignment: .leading, spacing: 6) {
                        Text(s.title).font(.headline)
                        Text(s.body).font(.callout).foregroundStyle(Theme.muted)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(20)
        }
        .background(Theme.bg.ignoresSafeArea())
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct AccuracyView: View {
    var body: some View {
        InfoPage(
            title: "How accurate is it?",
            intro: "TrueStance measures camber and toe by pressing your iPhone against each rim and tracking how it turns as you walk around the car. It is a useful check, not a calibrated instrument.",
            sections: [
                InfoSection(title: "What it is good for",
                            body: "Spotting a car that is clearly out of line, left and right wheels that don't match, and changes since a previous check, such as after a pothole or an alignment."),
                InfoSection(title: "What affects the result",
                            body: "A sloped floor, tyre pressures, a damaged or dirty rim, a phone case, and moving the phone while it measures. The measurement quality and repeatability scores show how well a particular check went."),
                InfoSection(title: "What it is not",
                            body: "It does not replace a shop's alignment rack and it is not a safety inspection. If your car pulls, wears tyres unevenly or the steering wheel is off-centre, have it checked by a professional."),
                InfoSection(title: "Specs",
                            body: "Factory specs you enter or paste from an AI assistant can be wrong. Check them against your manual or a shop printout before relying on a verdict."),
            ])
    }
}

struct PrivacyView: View {
    var body: some View {
        InfoPage(
            title: "Privacy",
            intro: "TrueStance has no accounts, no analytics and no advertising. Your cars and results stay on your iPhone.",
            sections: [
                InfoSection(title: "Stored on your device",
                            body: "Your vehicle details, alignment specs, check history and settings are saved only on this iPhone. We cannot see them."),
                InfoSection(title: "Motion sensors",
                            body: "The accelerometer and gyroscope are used while a check is running to work out wheel angles."),
                InfoSection(title: "Camera",
                            body: "The camera tracks where you are around the car during a check and reads your VIN when you scan it. Images are processed on the device and are never recorded, saved or sent anywhere."),
                InfoSection(title: "VIN lookup",
                            body: "When you tap Look up VIN, the VIN is sent to the US National Highway Traffic Safety Administration's public vPIC service to identify your car. Nothing else is sent."),
                InfoSection(title: "AI assistant links",
                            body: "If you choose ChatGPT, Claude or Gemini to find your specs, TrueStance copies a prompt describing your car (year, make, model, VIN if you entered one, tyre size) and opens that service. What you share there is governed by that service's own privacy policy."),
                InfoSection(title: "Notifications",
                            body: "Reminders are scheduled locally on your iPhone. No notification data leaves the device."),
                InfoSection(title: "Purchases",
                            body: "TrueStance Pro is bought through Apple. Apple handles payment and we never see your payment details."),
                InfoSection(title: "Sharing reports",
                            body: "A PDF report is only created and shared when you ask for it, to whichever app or person you choose."),
            ])
    }
}
