import Foundation

struct SampleTripStore: TripStore {
  func trips() -> [Trip] {
    [
      Trip(
        id: UUID(uuidString: "DAAB023D-B033-4CEF-A109-1FFEBAC7C2D4")!,
        title: "제주에서 보낸 이틀",
        start: Date(timeIntervalSince1970: 1_747_008_000),
        days: [
          StoryDay(
            id: "day-1", title: "5월 12일",
            stops: [
              StoryStop(
                id: "hyeopjae", name: "협재해변",
                point: StoryPoint(latitude: 33.3940, longitude: 126.2395),
                photos: [
                  StoryPhoto(id: "beach", caption: "협재의 에메랄드빛 바다", time: "10:30"),
                  StoryPhoto(
                    id: "basalt", caption: "파도가 스치는 검은 바위", time: "10:42", highlight: false),
                ]),
              StoryStop(
                id: "geum", name: "금오름",
                point: StoryPoint(latitude: 33.3554, longitude: 126.3058),
                photos: [StoryPhoto(id: "crater", caption: "금오름의 늦은 오후", time: "17:10")]),
            ]),
          StoryDay(
            id: "day-2", title: "5월 13일",
            stops: [
              StoryStop(
                id: "seongsan", name: "성산일출봉",
                point: StoryPoint(latitude: 33.4581, longitude: 126.9426),
                photos: [StoryPhoto(id: "sunrise", caption: "성산의 첫 햇살", time: "06:20")])
            ]),
        ])
    ]
  }
}
