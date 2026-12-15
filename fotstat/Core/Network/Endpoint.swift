import Foundation

enum HTTPMethod: String {
    case GET, POST, PUT, DELETE
}

struct Endpoint {
    let path: String
    let method: HTTPMethod
    var body: [String: Any]? = nil
    /// batch 엔드포인트(insertbatch/deletebatch)용 JSON 배열 본문.
    /// 설정되면 body 대신 이 배열이 직렬화된다.
    var arrayBody: [[String: Any]]? = nil
    /// Whether this call carries the user session. Public auth endpoints
    /// (login, register, guest, refresh) set this false so the client neither
    /// attaches a stale token nor tries to auto-refresh on a 401.
    var requiresAuth: Bool = true
}

extension Endpoint {
    /// 경로 + 쿼리 문자열. 값이 nil 이거나 빈 문자열인 항목은 뺀다. URLComponents 로
    /// 날짜·orderby 의 공백 같은 특수문자를 안전하게 인코딩하고, 항목 순서는 그대로 둔다.
    static func path(_ path: String, query: KeyValuePairs<String, String?>) -> String {
        var comps = URLComponents()
        comps.path = path
        let items = query.compactMap { name, value -> URLQueryItem? in
            guard let value, !value.isEmpty else { return nil }
            return URLQueryItem(name: name, value: value)
        }
        if !items.isEmpty { comps.queryItems = items }
        return comps.string ?? path
    }

    /// GET 목록: `path?key=id` (팀·경기·쿼터 단위 조회).
    static func list(_ path: String, _ key: String, _ id: Int) -> Endpoint {
        Endpoint(path: Endpoint.path(path, query: [key: "\(id)"]), method: .GET)
    }
}

// MARK: - Auth

extension Endpoint {
    /// createNewAccount: Apple 이메일로 이미 다른 계정이 있을 때(reason "email_in_use") 사용자가
    /// "Apple로 새 계정 만들기"를 고르면 true 로 다시 보낸다.
    static func appleLogin(identityToken: String, authorizationCode: String, name: String, createNewAccount: Bool = false) -> Endpoint {
        var body: [String: Any] = ["identityToken": identityToken]
        if !authorizationCode.isEmpty { body["authorizationCode"] = authorizationCode }
        if !name.isEmpty { body["name"] = name }
        if createNewAccount { body["createNewAccount"] = true }
        return Endpoint(path: "/apple-auth", method: .POST, body: body, requiresAuth: false)
    }

    /// 자격증명은 JSON 본문으로 보낸다. 예전 GET /jwt?email=&password= 는
    /// 비밀번호가 URL 에 실려 서버·프록시 로그에 남을 수 있어 사용하지 않는다.
    static func login(email: String, passwd: String) -> Endpoint {
        Endpoint(path: "/jwt", method: .POST, body: [
            "email": email, "password": passwd
        ], requiresAuth: false)
    }

    static func register(email: String, password: String, name: String) -> Endpoint {
        Endpoint(path: "/user", method: .POST, body: [
            "email": email, "password": password, "name": name
        ], requiresAuth: false)
    }

    static func guest() -> Endpoint {
        Endpoint(path: "/guest", method: .POST, requiresAuth: false)
    }

    static func refresh(token: String) -> Endpoint {
        Endpoint(path: "/refresh", method: .POST, body: ["refresh": token], requiresAuth: false)
    }

    static func upgradeAccount(email: String, password: String, name: String) -> Endpoint {
        Endpoint(path: "/account/upgrade", method: .POST, body: [
            "email": email, "password": password, "name": name
        ])
    }

    static func deleteAccount() -> Endpoint {
        Endpoint(path: "/account", method: .DELETE)
    }

    static func logout() -> Endpoint {
        Endpoint(path: "/logout", method: .POST)
    }
}

// MARK: - Team

extension Endpoint {
    static func teams(userId: Int) -> Endpoint {
        list("/team", "user", userId)
    }

    static func createTeam(userId: Int, name: String) -> Endpoint {
        Endpoint(path: "/team", method: .POST, body: ["user": userId, "name": name])
    }

    static func updateTeam(id: Int, userId: Int, name: String, duration: Int? = nil) -> Endpoint {
        var body: [String: Any] = ["id": id, "user": userId, "name": name]
        if let duration { body["duration"] = duration }
        return Endpoint(path: "/team", method: .PUT, body: body)
    }

    static func deleteTeam(id: Int) -> Endpoint {
        Endpoint(path: "/team", method: .DELETE, body: ["id": id])
    }
}

// MARK: - Player

extension Endpoint {
    static func players(teamId: Int) -> Endpoint {
        list("/player", "team", teamId)
    }

    static func createPlayer(teamId: Int, name: String, number: Int, position: String? = nil, birthdate: String? = nil) -> Endpoint {
        var body: [String: Any] = ["team": teamId, "name": name, "number": number]
        if let position { body["position"] = position }
        if let birthdate { body["birthdate"] = birthdate }
        return Endpoint(path: "/player", method: .POST, body: body)
    }

    static func updatePlayer(id: Int, teamId: Int, name: String, number: Int, position: String? = nil, birthdate: String? = nil) -> Endpoint {
        var body: [String: Any] = ["id": id, "team": teamId, "name": name, "number": number]
        if let position { body["position"] = position }
        // Always send birthdate on update so clearing it persists (nil/"" -> backend NULL).
        body["birthdate"] = birthdate ?? ""
        return Endpoint(path: "/player", method: .PUT, body: body)
    }

    static func deletePlayer(id: Int) -> Endpoint {
        Endpoint(path: "/player", method: .DELETE, body: ["id": id])
    }
}

// MARK: - Match

extension Endpoint {
    static func matches(teamId: Int) -> Endpoint {
        list("/match", "team", teamId)
    }

    // 예정 경기: matchdate >= now, 가까운 순. 페이지네이션 없이 전체.
    static func matchesUpcoming(teamId: Int, after: String) -> Endpoint {
        Endpoint(path: path("/match", query: [
            "team": "\(teamId)",
            "startmatchdate": after,
            "orderby": "matchdate asc",
        ]), method: .GET)
    }

    // 지난 경기: matchdate <= now, 최신순, 페이지네이션. page=1 응답에 total 포함.
    static func matchesPast(teamId: Int, before: String, page: Int, pagesize: Int) -> Endpoint {
        Endpoint(path: path("/match", query: [
            "team": "\(teamId)",
            "endmatchdate": before,
            "page": "\(page)",
            "pagesize": "\(pagesize)",
            "orderby": "matchdate desc",
        ]), method: .GET)
    }

    static func createMatch(teamId: Int, awayname: String, matchdate: String) -> Endpoint {
        Endpoint(path: "/match", method: .POST, body: [
            "team": teamId, "awayname": awayname, "matchdate": matchdate
        ])
    }

    static func updateMatch(id: Int, teamId: Int, awayname: String, matchdate: String) -> Endpoint {
        Endpoint(path: "/match", method: .PUT, body: [
            "id": id, "team": teamId, "awayname": awayname, "matchdate": matchdate
        ])
    }

    static func deleteMatch(id: Int) -> Endpoint {
        Endpoint(path: "/match", method: .DELETE, body: ["id": id])
    }
}

// MARK: - Quarter

extension Endpoint {
    static func quarters(matchId: Int) -> Endpoint {
        list("/quarter", "match", matchId)
    }

    static func createQuarter(matchId: Int, number: Int, duration: Int) -> Endpoint {
        Endpoint(path: "/quarter", method: .POST, body: ["match": matchId, "number": number, "duration": duration])
    }

    static func updateQuarterAwayGoals(id: Int, awaygoals: Int) -> Endpoint {
        Endpoint(path: "/quarter/awaygoals", method: .PUT, body: ["id": id, "awaygoals": awaygoals])
    }

    static func deleteQuarter(id: Int) -> Endpoint {
        Endpoint(path: "/quarter", method: .DELETE, body: ["id": id])
    }
}

// MARK: - Record

extension Endpoint {
    static func records(quarterId: Int) -> Endpoint {
        list("/record", "quarter", quarterId)
    }

    static func createRecord(quarterId: Int, playerId: Int, min: Int, goal: Int, assist: Int, yellowcard: Int, redcard: Int) -> Endpoint {
        Endpoint(path: "/record", method: .POST, body: [
            "quarter": quarterId, "player": playerId, "min": min, "goal": goal, "assist": assist,
            "yellowcard": yellowcard, "redcard": redcard
        ])
    }

    /// 수치만 갱신 — 쿼터·선수는 바꾸지 않는다.
    static func updateRecord(id: Int, min: Int, goal: Int, assist: Int, yellowcard: Int, redcard: Int) -> Endpoint {
        Endpoint(path: "/record/stats", method: .PUT, body: [
            "id": id, "min": min, "goal": goal, "assist": assist,
            "yellowcard": yellowcard, "redcard": redcard
        ])
    }

    static func deleteRecord(id: Int) -> Endpoint {
        Endpoint(path: "/record", method: .DELETE, body: ["id": id])
    }
}

// MARK: - Injury

extension Endpoint {
    /// 팀 전체 부상 이력. 복귀일(returndate)이 빈 값이면 현재 부상 중.
    static func injuries(teamId: Int) -> Endpoint {
        list("/injury", "team", teamId)
    }

    static func createInjury(playerId: Int, type: String, startdate: String, returndate: String, memo: String) -> Endpoint {
        Endpoint(path: "/injury", method: .POST, body: [
            "player": playerId, "type": type, "startdate": startdate,
            "returndate": returndate, "memo": memo
        ])
    }

    static func updateInjury(id: Int, playerId: Int, type: String, startdate: String, returndate: String, memo: String) -> Endpoint {
        // 항상 모든 필드를 보내 빈 값(복귀일 지움 등)이 백엔드 NULL로 반영되게 한다.
        Endpoint(path: "/injury", method: .PUT, body: [
            "id": id, "player": playerId, "type": type, "startdate": startdate,
            "returndate": returndate, "memo": memo
        ])
    }

    static func deleteInjury(id: Int) -> Endpoint {
        Endpoint(path: "/injury", method: .DELETE, body: ["id": id])
    }
}

// MARK: - Inbody

extension Endpoint {
    /// 팀 전체 인바디 측정 이력 — 선수별 그룹핑·최신값은 클라이언트에서 계산한다.
    static func inbodies(teamId: Int) -> Endpoint {
        list("/inbody", "team", teamId)
    }

    private static func inbodyBody(playerId: Int, testdate: String, height: Double, weight: Double, muscle: Double, fat: Double, rightleg: Double, leftleg: Double, score: Int) -> [String: Any] {
        // 0 값도 그대로 전송한다 — 서버가 0 을 NULL(미측정)로 저장한다
        [
            "player": playerId, "testdate": testdate,
            "height": height, "weight": weight, "muscle": muscle, "fat": fat,
            "rightleg": rightleg, "leftleg": leftleg, "score": score
        ]
    }

    /// (player, testdate)는 UNIQUE — 같은 검사일 재저장은 upsert 로 값만 갱신된다.
    static func createInbody(playerId: Int, testdate: String, height: Double, weight: Double, muscle: Double, fat: Double, rightleg: Double, leftleg: Double, score: Int) -> Endpoint {
        Endpoint(path: "/inbody", method: .POST,
                 body: inbodyBody(playerId: playerId, testdate: testdate, height: height, weight: weight, muscle: muscle, fat: fat, rightleg: rightleg, leftleg: leftleg, score: score))
    }

    static func updateInbody(id: Int, playerId: Int, testdate: String, height: Double, weight: Double, muscle: Double, fat: Double, rightleg: Double, leftleg: Double, score: Int) -> Endpoint {
        var body = inbodyBody(playerId: playerId, testdate: testdate, height: height, weight: weight, muscle: muscle, fat: fat, rightleg: rightleg, leftleg: leftleg, score: score)
        body["id"] = id
        return Endpoint(path: "/inbody", method: .PUT, body: body)
    }

    static func deleteInbody(id: Int) -> Endpoint {
        Endpoint(path: "/inbody", method: .DELETE, body: ["id": id])
    }

    /// 시트 일괄 입력 — 행 단위 upsert.
    static func saveInbodyBatch(entries: [[String: Any]]) -> Endpoint {
        Endpoint(path: "/inbody/batch", method: .POST, arrayBody: entries)
    }
}

// MARK: - Training

extension Endpoint {
    /// 팀 전체 훈련 세션 목록.
    static func trainings(teamId: Int) -> Endpoint {
        list("/training", "team", teamId)
    }

    static func createTraining(teamId: Int, trainingdate: String) -> Endpoint {
        Endpoint(path: "/training", method: .POST, body: [
            "team": teamId, "trainingdate": trainingdate
        ])
    }

    static func updateTraining(id: Int, teamId: Int, trainingdate: String) -> Endpoint {
        Endpoint(path: "/training", method: .PUT, body: [
            "id": id, "team": teamId, "trainingdate": trainingdate
        ])
    }

    static func deleteTraining(id: Int) -> Endpoint {
        Endpoint(path: "/training", method: .DELETE, body: ["id": id])
    }
}

// MARK: - Attendance

extension Endpoint {
    /// 팀 전체 참석 목록 — 세션별 그룹핑·선수별 집계는 클라이언트에서 한다.
    static func attendances(teamId: Int) -> Endpoint {
        list("/attendance", "team", teamId)
    }

    /// (training, player)는 UNIQUE — 서버가 upsert 하므로 재전송 시 min만 갱신된다.
    static func upsertAttendances(trainingId: Int, entries: [(player: Int, min: Int)]) -> Endpoint {
        Endpoint(path: "/attendance/batch", method: .POST, arrayBody: entries.map {
            ["training": trainingId, "player": $0.player, "min": $0.min]
        })
    }

    static func deleteAttendances(ids: [Int]) -> Endpoint {
        Endpoint(path: "/attendance/batch", method: .DELETE, arrayBody: ids.map { ["id": $0] })
    }
}

// MARK: - Stats

extension Endpoint {
    /// 선수 상세 통계 — 요약·스쿼드 집계·경기별 기록·부상 이력·훈련 참석을 한 번에.
    /// start/end 는 "yyyy-MM-dd"(inclusive), 비우면 전체 기간. 서버가 집계하므로
    /// 경기→쿼터→기록 fan-out(loadStatsRaw)이 필요 없다.
    static func playerStats(playerId: Int, start: String? = nil, end: String? = nil) -> Endpoint {
        Endpoint(path: path("/player/\(playerId)/stats", query: ["start": start, "end": end]), method: .GET)
    }
}

// MARK: - Report (xlsx 다운로드)

extension Endpoint {
    /// 경기기록표 xlsx. 집계·서식은 백엔드가 담당(웹과 동일 파일).
    /// start/end 는 "yyyy-MM-dd"(inclusive), 비우면 전체 기간.
    static func matchRecordReport(teamId: Int, start: String?, end: String?) -> Endpoint {
        Endpoint(path: path("/report/matchrecord", query: [
            "team": "\(teamId)", "start": start, "end": end,
        ]), method: .GET)
    }
}
