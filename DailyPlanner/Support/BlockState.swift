import Foundation

/// How a block on the timeline is drawn, from loudest to quietest.
enum BlockState {
    /// Open and running now.
    case current
    /// Open and not started yet, or the timeline isn't showing today.
    case upcoming
    /// Open and already over: still tickable.
    case missed
    case done

    init(block: Block, nowMinute: Int?) {
        if block.outcome == .done {
            self = .done
        } else if block.isCurrent(nowMinute: nowMinute) {
            self = .current
        } else if block.isPast(nowMinute: nowMinute) {
            self = .missed
        } else {
            self = .upcoming
        }
    }

    /// The state an open block would have at `span`, e.g. a drag's preview:
    /// a missed block dragged past now draws as upcoming.
    init(openAt span: Range<Int>, nowMinute: Int?) {
        if let nowMinute, span.contains(nowMinute) {
            self = .current
        } else if let nowMinute, span.upperBound <= nowMinute {
            self = .missed
        } else {
            self = .upcoming
        }
    }

    var spokenName: String {
        switch self {
        case .current: "current"
        case .upcoming: "upcoming"
        case .missed: "missed"
        case .done: "done"
        }
    }
}
