import Foundation

/// 클라이언트의 큰 창 가운데 본 창과 딸린 창(안내 창, 뒤를 어둡게 하는 막)을 가른다.
/// 창 목록만으로는 누가 누구의 주인인지 알 수 없어, 같은 프로세스의 본 창 위에 얹힌 더 크지 않은 창을 딸린 창으로 본다
public enum ClientWindowGroups {
    public struct Window: Equatable, Sendable {
        public let id: Int
        public let pid: Int32
        public let frame: CGRect

        public init(id: Int, pid: Int32, frame: CGRect) {
            self.id = id
            self.pid = pid
            self.frame = frame
        }
    }

    /// 본 창들. 한 번 본 창이 된 것(`known`)은 앞뒤 순서가 바뀌어도 그대로 본 창이다
    /// - Parameter windows: 큰 창들, 뒤에서 앞 순서
    public static func primaries(_ windows: [Window], known: Set<Int>) -> Set<Int> {
        var primaries = known.intersection(windows.map(\.id))
        for window in windows where !primaries.contains(window.id) {
            let center = CGPoint(x: window.frame.midX, y: window.frame.midY)
            let attached = windows.contains { base in
                primaries.contains(base.id) && base.pid == window.pid && base.frame.contains(center)
                    && base.frame.width >= window.frame.width && base.frame.height >= window.frame.height
            }
            if !attached { primaries.insert(window.id) }
        }
        return primaries
    }
}

/// 바탕화면 밖으로 나간 새 클라이언트 창을 둘 자리
public enum ClientPlacement {
    /// 창이 바탕화면에서 넘치면 옮길 왼쪽 위 자리 (가운데, 창이 더 크면 0). 안에 있거나 이미 그 자리면 nil
    public static func target(frame: CGRect, bounds: CGSize) -> CGPoint? {
        guard frame.maxX > bounds.width || frame.maxY > bounds.height || frame.minX < 0 || frame.minY < 0 else { return nil }
        let point = CGPoint(x: max(0, (bounds.width - frame.width) / 2), y: max(0, (bounds.height - frame.height) / 2))
        // 창 자리는 정수로 돌아온다
        return abs(point.x - frame.minX) < 1 && abs(point.y - frame.minY) < 1 ? nil : point
    }
}
