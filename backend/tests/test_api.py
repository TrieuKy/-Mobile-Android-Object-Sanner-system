from tests.conftest import FakeYoloDetector, make_test_jpeg_bytes

from app.ai.detector import set_detector_for_tests


def _register_and_auth_headers(client, username: str = "student_a", password: str = "secret123") -> tuple[dict[str, str], dict]:
    res = client.post(
        "/api/v1/auth/register",
        json={"username": username, "password": password},
    )
    assert res.status_code == 201, res.text
    data = res.json()
    return {"Authorization": f"Bearer {data['access_token']}"}, data


def test_health_and_models(client):
    health = client.get("/health")
    assert health.status_code == 200
    assert health.json()["status"] == "ok"

    models = client.get("/api/v1/models")
    assert models.status_code == 200
    items = models.json()
    assert any(m["model_id"] == "yolo11n-coco" for m in items)
    yolo = next(m for m in items if m["model_id"] == "yolo11n-coco")
    assert "bottle" in yolo["mapped_labels"]
    assert "dining table" in yolo["mapped_labels"]


def test_auth_lifecycle_and_delete_account(client):
    headers, reg = _register_and_auth_headers(client, "lan_grade6", "pass12345")
    assert reg["user"]["username"] == "lan_grade6"

    # Duplicate register fails with 409
    dup = client.post(
        "/api/v1/auth/register",
        json={"username": "lan_grade6", "password": "pass12345"},
    )
    assert dup.status_code == 409

    # Wrong password returns 401
    bad_login = client.post(
        "/api/v1/auth/login",
        json={"username": "lan_grade6", "password": "wrongpassword"},
    )
    assert bad_login.status_code == 401

    # Refresh rotates token
    refresh = client.post(
        "/api/v1/auth/refresh",
        json={"refresh_token": reg["refresh_token"]},
    )
    assert refresh.status_code == 200
    new_tokens = refresh.json()

    # Old refresh token cannot be reused
    reuse = client.post(
        "/api/v1/auth/refresh",
        json={"refresh_token": reg["refresh_token"]},
    )
    assert reuse.status_code == 401

    # Update settings
    upd = client.patch(
        "/api/v1/users/me/settings",
        headers={"Authorization": f"Bearer {new_tokens['access_token']}"},
        json={"daily_goal": 15, "confidence_threshold": 0.55},
    )
    assert upd.status_code == 200
    assert upd.json()["daily_goal"] == 15

    # Delete account cascades cleanly
    delete_res = client.delete(
        "/api/v1/users/me",
        headers={"Authorization": f"Bearer {new_tokens['access_token']}"},
    )
    assert delete_res.status_code == 204

    me_after = client.get(
        "/api/v1/users/me",
        headers={"Authorization": f"Bearer {new_tokens['access_token']}"},
    )
    assert me_after.status_code == 401


def test_detection_multi_object_mapping_and_edge_cases(client):
    headers, _ = _register_and_auth_headers(client, "scanner_kid")
    img_bytes = make_test_jpeg_bytes()

    # 1. Valid multi-object image
    res = client.post(
        "/api/v1/detections/images",
        headers=headers,
        files={"image": ("desk.jpg", img_bytes, "image/jpeg")},
        data={"confidence_threshold": "0.50"},
    )
    assert res.status_code == 200, res.text
    body = res.json()
    assert body["model_id"] == "yolo11n-coco"
    assert body["image_width"] == 320
    assert body["image_height"] == 240
    assert len(body["detections"]) == 4

    by_label = {d["label"]: d for d in body["detections"]}
    assert by_label["bottle"]["supported"] is True
    assert by_label["bottle"]["vocabulary"]["word"] == "Bottle"
    assert by_label["dining table"]["supported"] is True
    assert by_label["dining table"]["vocabulary"]["word"] == "Table"

    # Unmapped label ("wine glass") must NEVER fabricate a Grade 6 meaning
    assert by_label["wine glass"]["supported"] is False
    assert by_label["wine glass"]["vocabulary"] is None
    assert "chưa có bài học" in by_label["wine glass"]["status_message"].lower()

    # 2. High confidence threshold filters out lower-score objects (AT-05)
    res_high = client.post(
        "/api/v1/detections/images",
        headers=headers,
        files={"image": ("desk.jpg", img_bytes, "image/jpeg")},
        data={"confidence_threshold": "0.85"},
    )
    assert res_high.status_code == 200
    assert len(res_high.json()["detections"]) == 2

    # 3. Topic filter (SCAN-06) flags out-of-topic detections
    topics = client.get("/api/v1/topics").json()
    school_topic = next(t for t in topics if t["slug"] == "my-school")
    res_topic = client.post(
        "/api/v1/detections/images",
        headers=headers,
        files={"image": ("desk.jpg", img_bytes, "image/jpeg")},
        data={"topic_id": str(school_topic["id"])},
    )
    assert res_topic.status_code == 200
    dets_by_lbl = {d["label"]: d for d in res_topic.json()["detections"]}
    assert dets_by_lbl["book"]["in_selected_topic"] is True
    assert dets_by_lbl["bottle"]["in_selected_topic"] is False

    # 4. Invalid file returns 400
    bad = client.post(
        "/api/v1/detections/images",
        headers=headers,
        files={"image": ("fake.jpg", b"not-an-image", "image/jpeg")},
    )
    assert bad.status_code == 400
    assert bad.json()["error"]["code"] == "INVALID_IMAGE"

    # 5. Oversized file (>5MB) returns 413
    oversized = client.post(
        "/api/v1/detections/images",
        headers=headers,
        files={"image": ("huge.jpg", b"x" * (5 * 1024 * 1024 + 10), "image/jpeg")},
    )
    assert oversized.status_code == 413
    assert oversized.json()["error"]["code"] == "IMAGE_TOO_LARGE"

    # 6. Empty detections handled cleanly
    set_detector_for_tests(FakeYoloDetector(preset=[]))
    empty = client.post(
        "/api/v1/detections/images",
        headers=headers,
        files={"image": ("blank.jpg", img_bytes, "image/jpeg")},
    )
    assert empty.status_code == 200
    assert empty.json()["detections"] == []


def test_quiz_grading_no_answer_leak_and_idempotency(client):
    headers_a, _ = _register_and_auth_headers(client, "quiz_user_a")
    headers_b, _ = _register_and_auth_headers(client, "quiz_user_b")

    topics = client.get("/api/v1/topics").json()
    school_id = next(t["id"] for t in topics if t["slug"] == "my-school")

    quiz_res = client.get(f"/api/v1/quizzes/{school_id}?limit=3", headers=headers_a)
    assert quiz_res.status_code == 200
    quiz = quiz_res.json()
    assert len(quiz["questions"]) == 3
    for q in quiz["questions"]:
        assert "correct_answer" not in q

    # User B cannot submit User A's quiz attempt (IDOR check)
    idor = client.post(
        "/api/v1/quizzes/submit",
        headers=headers_b,
        json={
            "attempt_id": quiz["attempt_id"],
            "topic_id": school_id,
            "answers": [{"question_id": quiz["questions"][0]["id"], "selected_answer": "x"}],
        },
    )
    assert idor.status_code == 403

    # Submit answers (pick first option for each)
    answers_payload = [
        {"question_id": q["id"], "selected_answer": q["options"][0]}
        for q in quiz["questions"]
    ]
    sub1 = client.post(
        "/api/v1/quizzes/submit",
        headers=headers_a,
        json={
            "attempt_id": quiz["attempt_id"],
            "topic_id": school_id,
            "answers": answers_payload,
        },
    )
    assert sub1.status_code == 200
    result1 = sub1.json()
    assert result1["score"] == result1["first_try_correct"] * 10

    # Re-submitting same attempt does NOT award extra points (idempotent)
    sub2 = client.post(
        "/api/v1/quizzes/submit",
        headers=headers_a,
        json={
            "attempt_id": quiz["attempt_id"],
            "topic_id": school_id,
            "answers": answers_payload,
        },
    )
    assert sub2.status_code == 200
    assert sub2.json()["score"] == result1["score"]

    # Check progress summary matches exact points (not doubled)
    prog = client.get("/api/v1/progress", headers=headers_a).json()
    assert prog["total_quiz_points"] == result1["score"]
    assert prog["accuracy_percent"] == result1["accuracy_percent"]


def test_scans_progress_review_and_missions(client):
    headers, _ = _register_and_auth_headers(client, "explorer_6a")

    # Resolve vocabulary for local/hybrid mode
    resolve_res = client.post(
        "/api/v1/vocabulary/resolve",
        headers=headers,
        json={"model_id": "yolo11n-coco", "labels": ["bottle", "unknown_xyz"]},
    )
    assert resolve_res.status_code == 200
    items = resolve_res.json()["items"]
    bottle_vocab = items[0]["vocabulary"]
    assert bottle_vocab["word"] == "Bottle"
    assert items[1]["supported"] is False

    # Record scan session
    scan_res = client.post(
        "/api/v1/scans",
        headers=headers,
        json={
            "model_id": "yolo11n-coco",
            "scan_mode": "SCAN-01",
            "items": [
                {
                    "model_id": "yolo11n-coco",
                    "scan_mode": "SCAN-01",
                    "vocabulary_id": bottle_vocab["id"],
                    "raw_label": "bottle",
                    "confidence": 0.91,
                }
            ],
        },
    )
    assert scan_res.status_code == 201

    # Complete camera mission (SCAN-05)
    missions = client.get("/api/v1/missions", headers=headers).json()
    bottle_mission = next(m for m in missions if m["target_label"] == "bottle")

    # Reject wrong label
    wrong_m = client.post(
        f"/api/v1/missions/{bottle_mission['id']}/complete",
        headers=headers,
        json={"detected_label": "chair", "confidence": 0.9, "consecutive_frames": 3},
    )
    assert wrong_m.status_code == 400

    # Accept valid stable detection
    ok_m = client.post(
        f"/api/v1/missions/{bottle_mission['id']}/complete",
        headers=headers,
        json={"detected_label": "bottle", "confidence": 0.88, "consecutive_frames": 3},
    )
    assert ok_m.status_code == 200
    assert ok_m.json()["completed"] is True

    # Rewards automatically awarded (first_scan + mission_hunter)
    rewards = client.get("/api/v1/rewards", headers=headers).json()
    earned_codes = {r["code"] for r in rewards if r["earned"]}
    assert "first_scan" in earned_codes
    assert "mission_hunter" in earned_codes

    # Submit a review
    rev = client.post(
        "/api/v1/review",
        headers=headers,
        json={"vocabulary_id": bottle_vocab["id"], "is_correct": True},
    )
    assert rev.status_code == 200
    assert rev.json()["status"] == "learned"


def test_admin_rbac_and_batch_limits(client):
    student_headers, _ = _register_and_auth_headers(client, "normal_kid")
    topics = client.get("/api/v1/topics").json()
    school_id = topics[0]["id"]

    # Student cannot create vocabulary (403)
    forbidden = client.post(
        "/api/v1/admin/vocabulary",
        headers=student_headers,
        json={
            "topic_id": school_id,
            "word": "Crayon",
            "ipa": "/ˈkreɪ.ɒn/",
            "meaning_vi": "Bút sáp màu",
            "example_en": "I color with a crayon.",
            "example_vi": "Tôi tô màu bằng bút sáp.",
        },
    )
    assert forbidden.status_code == 403

    # Seeded admin can create, update, delete vocabulary
    admin_login = client.post(
        "/api/v1/auth/login",
        json={"username": "admin_ev6", "password": "AdminEV6@2026"},
    )
    assert admin_login.status_code == 200
    admin_headers = {"Authorization": f"Bearer {admin_login.json()['access_token']}"}

    created = client.post(
        "/api/v1/admin/vocabulary",
        headers=admin_headers,
        json={
            "topic_id": school_id,
            "word": "Crayon",
            "ipa": "/ˈkreɪ.ɒn/",
            "meaning_vi": "Bút sáp màu",
            "example_en": "I color with a crayon.",
            "example_vi": "Tôi tô màu bằng bút sáp.",
        },
    )
    assert created.status_code == 201
    vocab_id = created.json()["id"]

    updated = client.patch(
        f"/api/v1/admin/vocabulary/{vocab_id}",
        headers=admin_headers,
        json={"meaning_vi": "Bút màu sáp"},
    )
    assert updated.status_code == 200
    assert updated.json()["meaning_vi"] == "Bút màu sáp"

    deleted = client.delete(f"/api/v1/admin/vocabulary/{vocab_id}", headers=admin_headers)
    assert deleted.status_code == 204

    # Batch detection rejects >5 images
    img_bytes = make_test_jpeg_bytes()
    too_many = client.post(
        "/api/v1/detections/batch",
        headers=student_headers,
        files=[("images", (f"img{i}.jpg", img_bytes, "image/jpeg")) for i in range(6)],
    )
    assert too_many.status_code == 400
    assert too_many.json()["error"]["code"] == "BATCH_LIMIT_EXCEEDED"


def test_real_yolo11n_inference_on_sample_image(client):
    from pathlib import Path

    from app.ai.detector import YoloDetector

    sample_path = Path("../assets/images/test_objects.jpg")
    if not sample_path.exists():
        return

    headers, _ = _register_and_auth_headers(client, "yolo_real_tester")
    set_detector_for_tests(YoloDetector())
    res = client.post(
        "/api/v1/detections/images",
        headers=headers,
        files={"image": ("test_objects.jpg", sample_path.read_bytes(), "image/jpeg")},
        data={"confidence_threshold": "0.45"},
    )
    assert res.status_code == 200, res.text
    body = res.json()
    assert body["model_id"] == "yolo11n-coco"
    assert body["latency_ms"] < 3000.0
    detected_labels = {d["label"] for d in body["detections"]}
    assert "mouse" in detected_labels or "keyboard" in detected_labels
    supported_words = {
        d["vocabulary"]["word"] for d in body["detections"] if d["supported"] and d["vocabulary"]
    }
    assert len(supported_words) >= 1


def test_phase2_stt_games_recommendations_admin_and_offline_bundle(client):
    student_headers, _ = _register_and_auth_headers(client, "phase2_student")
    topics = client.get("/api/v1/topics").json()
    school_id = next(t["id"] for t in topics if t["slug"] == "my-school")

    # 1. FR12: sentence_fill & listening_choice question types + visual image_uri
    lessons = client.get(f"/api/v1/topics/{school_id}/lessons").json()
    assert lessons[0]["image_uri"].startswith("emoji:")

    fill_quiz = client.get(
        f"/api/v1/quizzes/{school_id}?limit=3&question_type=sentence_fill",
        headers=student_headers,
    )
    assert fill_quiz.status_code == 200
    assert all(q["type"] == "sentence_fill" for q in fill_quiz.json()["questions"])
    assert all("correct_answer" not in q for q in fill_quiz.json()["questions"])

    listen_quiz = client.get(
        f"/api/v1/quizzes/{school_id}?limit=3&question_type=listening_choice",
        headers=student_headers,
    )
    assert listen_quiz.status_code == 200
    for q in listen_quiz.json()["questions"]:
        assert q["type"] == "listening_choice"
        assert q["audio_text"]
        assert "correct_answer" not in q

    # 2. FR10: STT verification (transcript match only, no fabricated percentage)
    book_vocab = next(v for v in lessons if v["word"] == "Book")
    stt_ok = client.post(
        "/api/v1/speech/stt",
        headers=student_headers,
        json={
            "target_word": "Book",
            "recognized_text": "a book!",
            "vocabulary_id": book_vocab["id"],
        },
    )
    assert stt_ok.status_code == 200
    stt_body = stt_ok.json()
    assert stt_body["matched"] is True
    assert "score" not in stt_body and "percent" not in stt_body

    stt_noisy = client.post(
        "/api/v1/speech/stt",
        headers=student_headers,
        json={"target_word": "Book", "recognized_text": ""},
    )
    assert stt_noisy.status_code == 200
    assert stt_noisy.json()["matched"] is False

    # 3. FR17: Personalized recommendations
    rec = client.get("/api/v1/recommendations", headers=student_headers)
    assert rec.status_code == 200
    rec_data = rec.json()
    assert rec_data["reason_vi"]
    assert rec_data["suggested_topic"] is not None
    assert len(rec_data["scannable_suggestions"]) >= 1

    # 4. SCAN-08: Offline curriculum + YOLO label mapping bundle
    bundle = client.get("/api/v1/offline-bundle", headers=student_headers)
    assert bundle.status_code == 200
    bdata = bundle.json()
    assert len(bdata["topics"]) == 6
    assert len(bdata["vocabularies"]) >= 65
    assert "bottle" in bdata["label_mappings"]

    # 5. FR16: Admin stats & detection-label verification (student blocked with 403)
    assert client.get("/api/v1/admin/stats", headers=student_headers).status_code == 403
    assert client.get("/api/v1/admin/detection-labels", headers=student_headers).status_code == 403

    admin_login = client.post(
        "/api/v1/auth/login",
        json={"username": "admin_ev6", "password": "AdminEV6@2026"},
    )
    admin_headers = {"Authorization": f"Bearer {admin_login.json()['access_token']}"}

    stats = client.get("/api/v1/admin/stats", headers=admin_headers)
    assert stats.status_code == 200
    assert stats.json()["total_students"] >= 1
    assert stats.json()["verified_label_mappings"] >= 35

    labels_res = client.get("/api/v1/admin/detection-labels", headers=admin_headers)
    assert labels_res.status_code == 200
    first_label = labels_res.json()[0]
    toggled = client.patch(
        f"/api/v1/admin/detection-labels/{first_label['id']}",
        headers=admin_headers,
        json={"verified_by_teacher": False},
    )
    assert toggled.status_code == 200
    assert toggled.json()["verified_by_teacher"] is False


