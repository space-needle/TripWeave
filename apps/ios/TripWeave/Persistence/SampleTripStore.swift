import Foundation

struct SampleTripStore: TripStore {
  var language = AppLanguage.korean

  func trips() -> [Trip] {
    [
      Trip(
        id: UUID(uuidString: "DAAB023D-B033-4CEF-A109-1FFEBAC7C2D4")!,
        title: language.string("제주에서 보낸 이틀"),
        start: Date(timeIntervalSince1970: 1_747_008_000),
        days: [
          StoryDay(
            id: "day-1", title: language.string("5월 12일"),
            stops: [
              StoryStop(
                id: "hyeopjae", name: language.string("협재해변"),
                point: StoryPoint(latitude: 33.3940, longitude: 126.2395),
                photos: [
                  StoryPhoto(id: "beach", caption: language.string("협재의 에메랄드빛 바다"), time: "10:30"),
                  StoryPhoto(
                    id: "basalt", caption: language.string("파도가 스치는 검은 바위"), time: "10:42",
                    highlight: false),
                ]),
              StoryStop(
                id: "geum", name: language.string("금오름"),
                point: StoryPoint(latitude: 33.3554, longitude: 126.3058),
                photos: [
                  StoryPhoto(id: "crater", caption: language.string("금오름의 늦은 오후"), time: "17:10")
                ]),
            ]),
          StoryDay(
            id: "day-2", title: language.string("5월 13일"),
            stops: [
              StoryStop(
                id: "seongsan", name: language.string("성산일출봉"),
                point: StoryPoint(latitude: 33.4581, longitude: 126.9426),
                photos: [
                  StoryPhoto(id: "sunrise", caption: language.string("성산의 첫 햇살"), time: "06:20")
                ])
            ]),
        ])
    ]
  }
}
