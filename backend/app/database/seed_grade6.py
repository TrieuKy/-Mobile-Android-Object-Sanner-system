import re

from sqlalchemy import select
from sqlalchemy.orm import Session

from app.core.security import hash_password
from app.models.entities import (
    AIModel,
    DetectionLabel,
    Mission,
    Question,
    Reward,
    Topic,
    User,
    UserSettings,
    Vocabulary,
)

# Copyright-free Unicode visual symbols for Grade 6 flashcards & matching games (FR12)
WORD_VISUAL_MAP: dict[str, str] = {
    "Book": "emoji:📖",
    "Backpack": "emoji:🎒",
    "Laptop": "emoji:💻",
    "Keyboard": "emoji:⌨️",
    "Mouse": "emoji:🖱️",
    "Scissors": "emoji:✂️",
    "Desk": "emoji:🪵",
    "Ruler": "emoji:📏",
    "Pencil": "emoji:✏️",
    "Notebook": "emoji:📓",
    "Eraser": "emoji:🧽",
    "Pen": "emoji:🖊️",
    "Chair": "emoji:🪑",
    "Table": "emoji:🍽️",
    "Bed": "emoji:🛏️",
    "Sofa": "emoji:🛋️",
    "Television": "emoji:📺",
    "Fridge": "emoji:🧊",
    "Sink": "emoji:🚰",
    "Vase": "emoji:🏺",
    "Toothbrush": "emoji:🪥",
    "Teddy Bear": "emoji:🧸",
    "Door": "emoji:🚪",
    "Lamp": "emoji:💡",
    "Bottle": "emoji:🍾",
    "Cup": "emoji:☕",
    "Bowl": "emoji:🥣",
    "Spoon": "emoji:🥄",
    "Fork": "emoji:🍴",
    "Apple": "emoji:🍎",
    "Banana": "emoji:🍌",
    "Orange": "emoji:🍊",
    "Carrot": "emoji:🥕",
    "Sandwich": "emoji:🥪",
    "Pizza": "emoji:🍕",
    "Cake": "emoji:🎂",
    "Milk": "emoji:🥛",
    "Cat": "emoji:🐱",
    "Dog": "emoji:🐶",
    "Bird": "emoji:🐦",
    "Horse": "emoji:🐴",
    "Sheep": "emoji:🐑",
    "Cow": "emoji:🐄",
    "Elephant": "emoji:🐘",
    "Bear": "emoji:🐻",
    "Zebra": "emoji:🦓",
    "Giraffe": "emoji:🦒",
    "Fish": "emoji:🐟",
    "Plant": "emoji:🪴",
    "Bench": "emoji:🪑",
    "Tree": "emoji:🌳",
    "Flower": "emoji:🌼",
    "Leaf": "emoji:🍃",
    "River": "emoji:🏞️",
    "Mountain": "emoji:⛰️",
    "Sun": "emoji:☀️",
    "Clock": "emoji:⏰",
    "Phone": "emoji:📱",
    "Umbrella": "emoji:☂️",
    "Bag": "emoji:👜",
    "Bicycle": "emoji:🚲",
    "Car": "emoji:🚗",
    "Bus": "emoji:🚌",
    "Train": "emoji:🚆",
    "Boat": "emoji:⛵",
    "Ball": "emoji:⚽",
    "Kite": "emoji:🪁",
    "Traffic Light": "emoji:🚦",
}

TOPICS_DATA = [
    {
        "slug": "my-school",
        "name_en": "My School",
        "name_vi": "Trường học của em",
        "description": "Đồ dùng học tập, lớp học và các vật dụng quen thuộc ở trường lớp 6.",
        "icon_name": "school",
        "sort_order": 1,
    },
    {
        "slug": "my-house",
        "name_en": "My House",
        "name_vi": "Ngôi nhà của em",
        "description": "Đồ nội thất và các vật dụng thường ngày trong gia đình.",
        "icon_name": "home",
        "sort_order": 2,
    },
    {
        "slug": "food-and-drinks",
        "name_en": "Food & Drinks",
        "name_vi": "Đồ ăn & Thức uống",
        "description": "Hoa quả, món ăn, đồ uống và dụng cụ bàn ăn hằng ngày.",
        "icon_name": "restaurant",
        "sort_order": 3,
    },
    {
        "slug": "animals",
        "name_en": "Animals",
        "name_vi": "Thế giới động vật",
        "description": "Thú cưng, vật nuôi và các loài động vật gần gũi.",
        "icon_name": "pets",
        "sort_order": 4,
    },
    {
        "slug": "nature",
        "name_en": "Nature",
        "name_vi": "Thiên nhiên quanh em",
        "description": "Cây cối, hoa lá và cảnh vật thiên nhiên ngoài trời.",
        "icon_name": "park",
        "sort_order": 5,
    },
    {
        "slug": "daily-life",
        "name_en": "Daily Life",
        "name_vi": "Cuộc sống hằng ngày",
        "description": "Đồ dùng cá nhân, phương tiện giao thông và hoạt động thường ngày.",
        "icon_name": "wb_sunny",
        "sort_order": 6,
    },
]

# Format:
# (topic_slug, word, ipa, pos, meaning_vi, example_en, example_vi, model_labels_list)
VOCAB_DATA: list[tuple[str, str, str, str, str, str, str, list[str]]] = [
    # --- My School (12 words) ---
    ("my-school", "Book", "/bʊk/", "noun", "Quyển sách", "This is my English book.", "Đây là quyển sách tiếng Anh của tôi.", ["book"]),
    ("my-school", "Backpack", "/ˈbæk.pæk/", "noun", "Ba lô / Cặp sách", "I put my notebooks in my backpack.", "Tôi để vở vào trong ba lô của mình.", ["backpack"]),
    ("my-school", "Laptop", "/ˈlæp.tɒp/", "noun", "Máy tính xách tay", "My teacher uses a laptop in class.", "Cô giáo dùng máy tính xách tay trong lớp.", ["laptop"]),
    ("my-school", "Keyboard", "/ˈkiː.bɔːrd/", "noun", "Bàn phím", "This computer keyboard is very clean.", "Bàn phím máy tính này rất sạch.", ["keyboard"]),
    ("my-school", "Mouse", "/maʊs/", "noun", "Chuột máy tính", "Click the mouse to open the lesson.", "Nhấn chuột để mở bài học.", ["mouse"]),
    ("my-school", "Scissors", "/ˈsɪz.ərz/", "noun", "Cái kéo", "Be careful when you use scissors.", "Hãy cẩn thận khi em dùng kéo.", ["scissors"]),
    ("my-school", "Desk", "/desk/", "noun", "Bàn học", "My school bag is under the desk.", "Cặp sách của tôi ở dưới bàn học.", []),
    ("my-school", "Ruler", "/ˈruː.lər/", "noun", "Cây thước kẻ", "Can I borrow your ruler, please?", "Cho mình mượn thước kẻ được không?", []),
    ("my-school", "Pencil", "/ˈpen.səl/", "noun", "Bút chì", "I draw pictures with a pencil.", "Tôi vẽ tranh bằng bút chì.", []),
    ("my-school", "Notebook", "/ˈnoʊt.bʊk/", "noun", "Quyển vở ghi", "Write the new words in your notebook.", "Hãy chép các từ mới vào vở.", []),
    ("my-school", "Eraser", "/ɪˈreɪ.sər/", "noun", "Cục tẩy / Cục gôm", "There is a small eraser in my pencil case.", "Có một cục tẩy nhỏ trong hộp bút của tôi.", []),
    ("my-school", "Pen", "/pen/", "noun", "Cây bút mực", "She writes with a blue pen.", "Bạn ấy viết bằng bút mực xanh.", []),

    # --- My House (12 words) ---
    ("my-house", "Chair", "/tʃer/", "noun", "Cái ghế tựa", "Please sit on this chair.", "Mời bạn ngồi lên chiếc ghế này.", ["chair"]),
    ("my-house", "Table", "/ˈteɪ.bəl/", "noun", "Cái bàn", "Dinner is ready on the table.", "Bữa tối đã sẵn sàng trên bàn.", ["dining table"]),
    ("my-house", "Bed", "/bed/", "noun", "Cái giường", "I make my bed every morning.", "Tôi dọn giường mỗi buổi sáng.", ["bed"]),
    ("my-house", "Sofa", "/ˈsoʊ.fə/", "noun", "Ghế sô-pha", "My family watches TV on the sofa.", "Gia đình tôi xem TV trên ghế sô-pha.", ["couch"]),
    ("my-house", "Television", "/ˈtel.ə.vɪʒ.ən/", "noun", "Ti-vi", "There is a big television in the living room.", "Có một chiếc ti-vi lớn trong phòng khách.", ["tv"]),
    ("my-house", "Fridge", "/frɪdʒ/", "noun", "Tủ lạnh", "The cold milk is in the fridge.", "Sữa lạnh ở trong tủ lạnh.", ["refrigerator"]),
    ("my-house", "Sink", "/sɪŋk/", "noun", "Bồn rửa", "Wash your hands at the sink.", "Hãy rửa tay ở bồn rửa.", ["sink"]),
    ("my-house", "Vase", "/veɪs/", "noun", "Bình hoa", "My mom puts fresh flowers in the vase.", "Mẹ tôi cắm hoa tươi vào bình hoa.", ["vase"]),
    ("my-house", "Toothbrush", "/ˈtuːθ.brʌʃ/", "noun", "Bàn chải đánh răng", "I brush my teeth with my toothbrush.", "Tôi đánh răng bằng bàn chải của mình.", ["toothbrush"]),
    ("my-house", "Teddy Bear", "/ˈted.i ber/", "noun", "Gấu bông", "My little sister hugs her teddy bear.", "Em gái tôi ôm chú gấu bông.", ["teddy bear"]),
    ("my-house", "Door", "/dɔːr/", "noun", "Cánh cửa", "Please close the door softly.", "Làm ơn đóng cửa nhẹ nhàng nhé.", []),
    ("my-house", "Lamp", "/læmp/", "noun", "Đèn bàn", "Turn on the lamp when you read.", "Hãy bật đèn bàn khi đọc sách.", []),

    # --- Food & Drinks (13 words) ---
    ("food-and-drinks", "Bottle", "/ˈbɒt.əl/", "noun", "Cái chai", "This is my water bottle.", "Đây là chai nước của tôi.", ["bottle"]),
    ("food-and-drinks", "Cup", "/kʌp/", "noun", "Cái cốc / Cái tách", "She drinks warm milk from a cup.", "Bạn ấy uống sữa ấm từ chiếc cốc.", ["cup"]),
    ("food-and-drinks", "Bowl", "/boʊl/", "noun", "Cái bát / Cái tô", "I eat a bowl of noodles for breakfast.", "Tôi ăn một tô mì vào bữa sáng.", ["bowl"]),
    ("food-and-drinks", "Spoon", "/spuːn/", "noun", "Cái thìa / Cái muỗng", "Use a spoon to eat soup.", "Dùng thìa để ăn súp nhé.", ["spoon"]),
    ("food-and-drinks", "Fork", "/fɔːrk/", "noun", "Cái nĩa", "Put the fork next to the plate.", "Đặt chiếc nĩa bên cạnh cái đĩa.", ["fork"]),
    ("food-and-drinks", "Apple", "/ˈæp.əl/", "noun", "Quả táo", "An apple a day keeps you healthy.", "Mỗi ngày một quả táo giúp bạn khỏe mạnh.", ["apple"]),
    ("food-and-drinks", "Banana", "/bəˈnæn.ə/", "noun", "Quả chuối", "Monkeys love eating bananas.", "Khỉ rất thích ăn chuối.", ["banana"]),
    ("food-and-drinks", "Orange", "/ˈɔːr.ɪndʒ/", "noun", "Quả cam", "This orange is sweet and juicy.", "Quả cam này ngọt và mọng nước.", ["orange"]),
    ("food-and-drinks", "Carrot", "/ˈkær.ət/", "noun", "Củ cà rốt", "Rabbits like fresh carrots.", "Thỏ thích ăn cà rốt tươi.", ["carrot"]),
    ("food-and-drinks", "Sandwich", "/ˈsæn.wɪtʃ/", "noun", "Bánh mì kẹp", "I bring a sandwich for lunch.", "Tôi mang theo bánh mì kẹp cho bữa trưa.", ["sandwich"]),
    ("food-and-drinks", "Pizza", "/ˈpiːt.sə/", "noun", "Bánh pi-da", "We share a cheese pizza at the party.", "Chúng tôi chia nhau bánh pizza phô mai ở bữa tiệc.", ["pizza"]),
    ("food-and-drinks", "Cake", "/keɪk/", "noun", "Bánh ngọt / Bánh kem", "Happy birthday! Here is your cake.", "Chúc mừng sinh nhật! Bánh kem của bạn đây.", ["cake"]),
    ("food-and-drinks", "Milk", "/mɪlk/", "noun", "Sữa", "Drinking milk helps us grow tall.", "Uống sữa giúp chúng ta cao lớn.", []),

    # --- Animals (11 words) ---
    ("animals", "Cat", "/kæt/", "noun", "Con mèo", "My cat sleeps near the window.", "Con mèo của tôi ngủ gần cửa sổ.", ["cat"]),
    ("animals", "Dog", "/dɒɡ/", "noun", "Con chó", "The friendly dog plays in the yard.", "Chú chó thân thiện chơi ngoài sân.", ["dog"]),
    ("animals", "Bird", "/bɜːrd/", "noun", "Con chim", "A small bird sings in the morning.", "Một chú chim nhỏ hót vào buổi sáng.", ["bird"]),
    ("animals", "Horse", "/hɔːrs/", "noun", "Con ngựa", "The horse runs very fast on the field.", "Con ngựa chạy rất nhanh trên cánh đồng.", ["horse"]),
    ("animals", "Sheep", "/ʃiːp/", "noun", "Con cừu", "White sheep are eating green grass.", "Những chú cừu trắng đang ăn cỏ xanh.", ["sheep"]),
    ("animals", "Cow", "/kaʊ/", "noun", "Con bò", "Cows give us fresh milk every day.", "Bò cho chúng ta sữa tươi mỗi ngày.", ["cow"]),
    ("animals", "Elephant", "/ˈel.ɪ.fənt/", "noun", "Con voi", "The elephant has a long trunk.", "Con voi có một chiếc vòi dài.", ["elephant"]),
    ("animals", "Bear", "/ber/", "noun", "Con gấu", "A brown bear lives in the forest.", "Một chú gấu nâu sống trong rừng.", ["bear"]),
    ("animals", "Zebra", "/ˈziː.brə/", "noun", "Ngựa vằn", "A zebra has black and white stripes.", "Ngựa vằn có sọc đen và trắng.", ["zebra"]),
    ("animals", "Giraffe", "/dʒəˈræf/", "noun", "Hươu cao cổ", "The giraffe has a very long neck.", "Hươu cao cổ có chiếc cổ rất dài.", ["giraffe"]),
    ("animals", "Fish", "/fɪʃ/", "noun", "Con cá", "Colorful fish swim in the pond.", "Những chú cá nhiều màu sắc bơi trong ao.", []),

    # --- Nature (8 words) ---
    ("nature", "Plant", "/plænt/", "noun", "Cây xanh / Chậu cây", "I water the potted plant every afternoon.", "Tôi tưới chậu cây vào mỗi buổi chiều.", ["potted plant"]),
    ("nature", "Bench", "/bentʃ/", "noun", "Ghế đá / Ghế dài công viên", "Grandpa sits on the park bench.", "Ông ngồi trên ghế dài trong công viên.", ["bench"]),
    ("nature", "Tree", "/triː/", "noun", "Cái cây", "There is a tall tree in our schoolyard.", "Có một cái cây cao trong sân trường tôi.", []),
    ("nature", "Flower", "/ˈflaʊ.ər/", "noun", "Bông hoa", "This yellow flower smells nice.", "Bông hoa màu vàng này có mùi thơm dễ chịu.", []),
    ("nature", "Leaf", "/liːf/", "noun", "Chiếc lá", "A green leaf falls from the tree.", "Một chiếc lá xanh rơi xuống từ trên cây.", []),
    ("nature", "River", "/ˈrɪv.ər/", "noun", "Dòng sông", "The river flows through my hometown.", "Dòng sông chảy qua quê hương tôi.", []),
    ("nature", "Mountain", "/ˈmaʊn.tən/", "noun", "Ngọn núi", "We see high mountains in the distance.", "Chúng tôi nhìn thấy những ngọn núi cao ở đằng xa.", []),
    ("nature", "Sun", "/sʌn/", "noun", "Mặt trời", "The sun shines brightly today.", "Hôm nay mặt trời chiếu sáng rực rỡ.", []),

    # --- Daily Life (12 words) ---
    ("daily-life", "Clock", "/klɒk/", "noun", "Đồng hồ", "Look at the clock! It is seven o'clock.", "Nhìn đồng hồ kìa! Đã bảy giờ rồi.", ["clock"]),
    ("daily-life", "Phone", "/foʊn/", "noun", "Điện thoại", "I use my phone to scan objects and learn English.", "Tôi dùng điện thoại để quét vật thể và học tiếng Anh.", ["cell phone"]),
    ("daily-life", "Umbrella", "/ʌmˈbrel.ə/", "noun", "Cái ô / Cái dù", "Take an umbrella because it is raining.", "Hãy mang theo ô vì trời đang mưa.", ["umbrella"]),
    ("daily-life", "Bag", "/bæɡ/", "noun", "Túi xách", "Mom carries a brown bag to the market.", "Mẹ mang chiếc túi màu nâu đi chợ.", ["handbag", "suitcase"]),
    ("daily-life", "Bicycle", "/ˈbaɪ.sɪ.kəl/", "noun", "Xe đạp", "I ride my bicycle to school every morning.", "Tôi đạp xe đến trường mỗi sáng.", ["bicycle"]),
    ("daily-life", "Car", "/kɑːr/", "noun", "Xe ô tô", "My dad drives a blue car.", "Bố tôi lái một chiếc ô tô màu xanh.", ["car"]),
    ("daily-life", "Bus", "/bʌs/", "noun", "Xe buýt", "Many students go to school by bus.", "Nhiều học sinh đi học bằng xe buýt.", ["bus"]),
    ("daily-life", "Train", "/treɪn/", "noun", "Tàu hỏa", "The train arrives at the station on time.", "Đoàn tàu đến ga đúng giờ.", ["train"]),
    ("daily-life", "Boat", "/boʊt/", "noun", "Con thuyền", "They go fishing in a small wooden boat.", "Họ đi câu cá trên một chiếc thuyền gỗ nhỏ.", ["boat"]),
    ("daily-life", "Ball", "/bɔːl/", "noun", "Quả bóng", "Let's play with the ball after class!", "Cùng chơi bóng sau giờ học nhé!", ["sports ball"]),
    ("daily-life", "Kite", "/kaɪt/", "noun", "Cánh diều", "Children fly kites on windy days.", "Trẻ em thả diều vào những ngày có gió.", ["kite"]),
    ("daily-life", "Traffic Light", "/ˈtræf.ɪk laɪt/", "noun", "Đèn giao thông", "Stop when the traffic light is red.", "Dừng lại khi đèn giao thông màu đỏ.", ["traffic light"]),
]

MISSIONS_DATA = [
    ("find-bottle", "Find a Bottle", "Tìm một cái chai (Bottle)", "bottle", "Bottle", 0.50, 2, 20),
    ("find-book", "Find a Book", "Tìm một quyển sách (Book)", "book", "Book", 0.50, 2, 20),
    ("find-cup", "Find a Cup", "Tìm một cái cốc (Cup)", "cup", "Cup", 0.50, 2, 20),
    ("find-chair", "Find a Chair", "Tìm một cái ghế (Chair)", "chair", "Chair", 0.50, 2, 20),
    ("find-phone", "Find a Phone", "Tìm một chiếc điện thoại (Phone)", "cell phone", "Phone", 0.50, 2, 20),
    ("find-backpack", "Find a Backpack", "Tìm một chiếc ba lô (Backpack)", "backpack", "Backpack", 0.50, 2, 25),
]

REWARDS_DATA = [
    ("first_scan", "Nhà thám hiểm nhí", "Hoàn thành lần quét vật thể học tiếng Anh đầu tiên!", "explore"),
    ("five_words", "Chăm chỉ mỗi ngày", "Đánh dấu đã học ít nhất 5 từ vựng lớp 6.", "auto_stories"),
    ("first_quiz", "Chinh phục trắc nghiệm", "Hoàn thành bài trắc nghiệm đầu tiên.", "quiz"),
    ("mission_hunter", "Thợ săn đồ vật", "Hoàn thành nhiệm vụ tìm vật thể bằng camera.", "emoji_events"),
    ("vocab_master_20", "Siêu sao từ vựng lớp 6", "Đạt mốc 20 từ vựng đã học hoặc thành thạo.", "workspace_premium"),
]


def seed_database(db: Session) -> None:
    """Idempotently seeds AI models, Grade 6 topics, vocabulary, label mappings, questions, missions, rewards, and default admin."""
    # 1. AI Models
    models_to_seed = [
        AIModel(
            model_id="yolo11n-coco",
            display_name="YOLO11 Nano (COCO 80)",
            version="11.0.0",
            runtime="ultralytics-pytorch-server",
            input_size="640x640",
            license="AGPL-3.0 (Ultralytics)",
            default_conf=0.45,
            default_iou=0.50,
            is_active=True,
        ),
        AIModel(
            model_id="yolo11n-tflite-offline",
            display_name="YOLO11 Nano TFLite (On-Device Offline)",
            version="11.0.0",
            runtime="tflite-on-device-yolo",
            input_size="640x640",
            license="AGPL-3.0 (Ultralytics)",
            default_conf=0.45,
            default_iou=0.50,
            is_active=True,
        ),
        AIModel(
            model_id="efficientdet-lite0-legacy",
            display_name="EfficientDet Lite0 (Legacy On-Device)",
            version="1.0.0",
            runtime="tflite-on-device",
            input_size="320x320",
            license="Apache-2.0",
            default_conf=0.50,
            default_iou=0.50,
            is_active=True,
        ),
    ]
    for model in models_to_seed:
        if db.get(AIModel, model.model_id) is None:
            db.add(model)
    db.flush()

    # 2. Topics
    topic_by_slug: dict[str, Topic] = {}
    for item in TOPICS_DATA:
        existing = db.scalar(select(Topic).where(Topic.slug == item["slug"]))
        if existing is None:
            existing = Topic(**item)
            db.add(existing)
            db.flush()
        topic_by_slug[item["slug"]] = existing

    # 3. Vocabularies + Detection Label Mappings
    vocab_by_word: dict[str, Vocabulary] = {}
    for topic_slug, word, ipa, pos, meaning_vi, ex_en, ex_vi, labels in VOCAB_DATA:
        topic = topic_by_slug[topic_slug]
        visual_uri = WORD_VISUAL_MAP.get(word)
        vocab = db.scalar(
            select(Vocabulary).where(
                Vocabulary.topic_id == topic.id,
                Vocabulary.word == word,
            )
        )
        if vocab is None:
            vocab = Vocabulary(
                topic_id=topic.id,
                word=word,
                ipa=ipa,
                part_of_speech=pos,
                meaning_vi=meaning_vi,
                example_en=ex_en,
                example_vi=ex_vi,
                image_uri=visual_uri,
                level="grade_6",
                is_scannable=len(labels) > 0,
                verified_by_teacher=True,
            )
            db.add(vocab)
            db.flush()
        elif vocab.image_uri is None and visual_uri is not None:
            vocab.image_uri = visual_uri
        vocab_by_word[word] = vocab

        for model_id in (
            "yolo11n-coco",
            "yolo11n-tflite-offline",
            "efficientdet-lite0-legacy",
        ):
            for raw_label in labels:
                norm_label = raw_label.strip().lower()
                existing_map = db.scalar(
                    select(DetectionLabel).where(
                        DetectionLabel.model_id == model_id,
                        DetectionLabel.model_label == norm_label,
                    )
                )
                if existing_map is None:
                    db.add(
                        DetectionLabel(
                            model_id=model_id,
                            model_label=norm_label,
                            vocabulary_id=vocab.id,
                            verified_by_teacher=True,
                        )
                    )
    db.flush()

    # 4. Quiz & Game Questions (4 varied types per vocabulary word, idempotent per type)
    all_vocabs = list(vocab_by_word.values())
    for topic in topic_by_slug.values():
        topic_vocabs = [v for v in all_vocabs if v.topic_id == topic.id]
        for idx, vocab in enumerate(topic_vocabs):
            existing_types = set(
                db.scalars(
                    select(Question.type).where(Question.vocabulary_id == vocab.id)
                ).all()
            )

            # Deterministic distractors from same topic (or fallback to all vocabs)
            pool = [v for v in topic_vocabs if v.id != vocab.id]
            if len(pool) < 3:
                pool = [v for v in all_vocabs if v.id != vocab.id]
            distractors = [pool[(idx + offset) % len(pool)] for offset in (1, 2, 3)]

            meaning_options = [vocab.meaning_vi] + [d.meaning_vi for d in distractors]
            shift = idx % 4
            meaning_options = meaning_options[shift:] + meaning_options[:shift]

            word_options = [vocab.word] + [d.word for d in distractors]
            shift2 = (idx + 2) % 4
            word_options = word_options[shift2:] + word_options[:shift2]

            # Question 1: English -> Vietnamese meaning
            if "meaning_choice" not in existing_types:
                db.add(
                    Question(
                        topic_id=topic.id,
                        vocabulary_id=vocab.id,
                        type="meaning_choice",
                        prompt=f'Nghĩa tiếng Việt của từ "{vocab.word}" ({vocab.ipa}) là gì?',
                        options=meaning_options,
                        correct_answer=vocab.meaning_vi,
                        explanation=f'"{vocab.word}" ({vocab.ipa}) nghĩa là "{vocab.meaning_vi}". Ví dụ: {vocab.example_en}',
                    )
                )

            # Question 2: Vietnamese -> English word
            if "word_choice" not in existing_types:
                db.add(
                    Question(
                        topic_id=topic.id,
                        vocabulary_id=vocab.id,
                        type="word_choice",
                        prompt=f'Từ tiếng Anh nào có nghĩa là "{vocab.meaning_vi}"?',
                        options=word_options,
                        correct_answer=vocab.word,
                        explanation=f'"{vocab.meaning_vi}" trong tiếng Anh là "{vocab.word}" ({vocab.ipa}).',
                    )
                )

            # Question 3 (FR12): Fill in the blank in Grade 6 example sentence
            if "sentence_fill" not in existing_types:
                pattern = re.compile(re.escape(vocab.word) + r"s?", re.IGNORECASE)
                blanked = pattern.sub("_____", vocab.example_en, count=1)
                if "_____" not in blanked:
                    blanked = f"This is a _____ ({vocab.meaning_vi})."
                shift3 = (idx + 1) % 4
                fill_options = [vocab.word] + [d.word for d in distractors]
                fill_options = fill_options[shift3:] + fill_options[:shift3]
                db.add(
                    Question(
                        topic_id=topic.id,
                        vocabulary_id=vocab.id,
                        type="sentence_fill",
                        prompt=f'Hoàn thành câu tiếng Anh sau:\n"{blanked}"\n(Gợi ý: {vocab.example_vi})',
                        options=fill_options,
                        correct_answer=vocab.word,
                        explanation=f'Câu hoàn chỉnh: "{vocab.example_en}" ({vocab.example_vi}).',
                    )
                )

            # Question 4 (FR12): Listening game — audio_text is provided via API without leaking word in prompt
            if "listening_choice" not in existing_types:
                shift4 = (idx + 3) % 4
                listen_options = [vocab.meaning_vi] + [d.meaning_vi for d in distractors]
                listen_options = listen_options[shift4:] + listen_options[:shift4]
                db.add(
                    Question(
                        topic_id=topic.id,
                        vocabulary_id=vocab.id,
                        type="listening_choice",
                        prompt="Hãy nhấn loa nghe phát âm và chọn nghĩa tiếng Việt đúng của từ bạn vừa nghe:",
                        options=listen_options,
                        correct_answer=vocab.meaning_vi,
                        explanation=f'Từ bạn vừa nghe là "{vocab.word}" ({vocab.ipa}) — nghĩa là "{vocab.meaning_vi}".',
                    )
                )

    # 5. Camera Scan Missions (P1)
    for code, title_en, title_vi, target_label, word, min_conf, req_frames, pts in MISSIONS_DATA:
        if db.scalar(select(Mission).where(Mission.code == code)) is None:
            vocab = vocab_by_word.get(word)
            db.add(
                Mission(
                    code=code,
                    title_en=title_en,
                    title_vi=title_vi,
                    target_label=target_label,
                    vocabulary_id=vocab.id if vocab else None,
                    min_confidence=min_conf,
                    required_frames=req_frames,
                    reward_points=pts,
                )
            )

    # 6. Rewards
    for code, name_vi, description, icon in REWARDS_DATA:
        if db.scalar(select(Reward).where(Reward.code == code)) is None:
            db.add(Reward(code=code, name_vi=name_vi, description=description, icon=icon))

    # 7. Default admin account for curriculum management demo
    if db.scalar(select(User).where(User.username == "admin_ev6")) is None:
        admin = User(
            username="admin_ev6",
            password_hash=hash_password("AdminEV6@2026"),
            role="admin",
        )
        db.add(admin)
        db.flush()
        db.add(UserSettings(user_id=admin.id))

    db.commit()
