# WMAX — kod darajasidagi workflow review

Sana: 2026-11-09. Commit: `0fea90e`.
Ilova kodi o‘zgartirilmadi. Avvaldan mavjud ikki review fayli saqlandi.
Production, bemor yozuvlari va tashqi xabar/to‘lov xizmatlari ishlatilmadi.

## Dalil darajalari va qamrov

- **Lokal reproduksiya**: amaldagi Python metodlari, ORM obyektlari,
  Pydantic validatsiyasi yoki SQLAlchemy PostgreSQL JSON bind processorida
  sintetik input bilan ko‘rilgan natija. Bu PostgreSQL integratsiya testi emas.
- **Kod tahlili**: endpoint, chaqirilgan servis/repository va tegishli model
  yoki mijoz o‘rtasidagi yo‘l o‘qildi; runtime reproduksiya bajarilmadi.
- **Oldingi topilma**: 2026-11-08/09 reviewdagi muammo qayta ko‘rildi.
  Oldingi DB reproduksiyasi yangi bajarilgan tekshiruv sifatida ko‘rsatilmaydi.

| Qism | Tekshirilgan yo‘l |
|---|---|
| Backend start/config | main.py, core/config.py, db.py, security.py, rate_limit.py, rls.py |
| Auth | router.py, service.py, deps.py, scope.py, clinical_scope.py, device.py, field_policy.py, refresh/account/access/relative repos |
| Klinik API | patients, profile, tasks, alerts, devices, orphans, SOS, relatives, surveys, billing, platform, realtime, ai_clinical endpointlari va asosiy chaqiruvlari |
| Persistence | schema.pydagi tegishli modellar; profile/audited/patient/reading/task/baseline repos; boshlang‘ich va health-data RLS siyosatlari |
| Telemetriya | ingest → pipeline/health_data → Reading/HealthSample → baseline/signal → alert/task/notification |
| Lifecycle | monitoring_policy, patient_relationship_service, lifecycle_service, escalation worker |
| Delivery | notification_service, notifier/main.py, SMS adapteri, emergency dispatcher; Telegram handlerlari tanlab |
| Algoritm | algo/signal.py, baseline.py; domain attribution/assignment/quality/status/access/entitlement/responsibility |
| Web | clinic-api, family-api, clinic session/realtime, patient detail/profile va family portal/dashboard oqimlari |
| Mobil | API/session/device credential/native bridge/auto-sync/dashboard; Wear outbox/upload worker; HealthKit bridge |
| Release | Enterprise CI PG/Flutter gate, Compose DB/API ulanishi, deploy.sh va rollback.sh |

Bu jadval butun repodagi har bir faylning har bir satri tekshirildi degani emas.
UI dizaynining barcha holatlari, barcha Telegram komandalarining to‘liq auditi,
native sensor callbacklarining har bir kombinatsiyasi va release skriptlarining
barcha failure holatlari hali to‘liq tekshirilmagan. Quyidagi topilmalar shu
cheklovlardan qat’i nazar aniq kod yo‘llariga tayanadi.

## Yangi topilmalar

### N1 · P1 — field-level ruxsat runtime yozish yo‘liga ulanmagan

Manba: `backend/app/api/profile.py:118,125`,
`backend/app/repositories/audited_repo.py:42`,
`backend/app/auth/field_policy.py:100`.

Endpoint faqat entityga biror maydon yozish mumkinligini tekshiradi. Keyin
requestdagi barcha maydonlarni `update_with_audit()`ga beradi; bu metod
`assert_can_edit()`ni chaqirmaydi. `assert_can_edit()` chaqiruvlari faqat testlarda.
Qarovchi `primary_icd10`, qon guruhi yoki tug‘ilgan sanani o‘zgartira oladi;
patient address cheklovi ham maydon darajasida ishlamaydi. Alohida
`patients.py` PATCH yo‘li ham nurse uchun field policyga ulanmagan.

Lokal reproduksiya: policy `primary_icd10` uchun False qaytardi, actual
repository esa qiymatni o‘zgartirdi. ASGI PATCH sinovida relative principal
bilan `primary_icd10=I50` mutatsiyasi 200 berdi. Bu sinovda auth/patient scope
va keyingi profil o‘qish stub qilindi; haqiqiy mutation handler/repository
ishlatildi. To‘liq DB/HTTP isboti emas. Oddiy production handler mutatsiyadan
keyin commit qiladi, keyingi profil o‘qish esa N2 sabab xato berishi mumkin.

Fix: har bir create/update/delete/set-primary amali uchun tegishli maydon va
actionni tekshirish; barcha parallel endpointlarga bir xil qoida. Regression:
relative/nurse/patient tomonidan taqiqlangan maydon yuborilganda 403 va DB o‘zgarmasligi.

### N2 · P1 — oddiy klinik profil va admission CRUD ham buzilgan

Manba: `backend/app/api/profile.py:61`,
`backend/app/repositories/profile_repo.py:319,334`,
`backend/app/models/schema.py:721,886`, `backend/app/schemas/profile.py:182`.

Oldingi context builder xatosidan tashqari, `GET /patients/{id}/profile`
har safar `list_admissions()`ni chaqiradi. U ham mavjud bo‘lmagan
`PatientAdmission.admitted_at`da AttributeError beradi, admission bo‘lmasa ham.
Admission POST eski maydonlarni outcome aliasiga uzatadi; kerakli mapped
`kind` va `occurred_at` to‘ldirilmaydi. Konstruktor xato bermaydi, chunki
Base barcha nomlarni qabul qiladi, lekin DB NOT NULL maydonlari bo‘sh qoladi.

Lokal reproduksiya: repository list chaqiruvi AttributeError;
AdmissionCreate orqali yasalgan ORM obyektida kind=None, occurred_at=None.
Fix bir queryni almashtirishdan kengroq: admission/outcome kontrakti va
endpoint response moslashtirilishi kerak.

### N3 · P1 — oilaning asosiy status oynasi amaldagi ORMda AttributeError beradi

Manba: `backend/app/services/relative_service.py:270`,
`backend/app/repositories/relative_repo.py:35`, `backend/app/models/schema.py:184`.

PatientAccess modelida `relation` bor, `relationship` yo‘q. Login repositorysi
relationshipni vaqtincha Python atributi qilib qo‘shadi; keyingi HTTP requestda
token orqali yangi ORM obyekt yuklanganda u mavjud emas. `get_relative_view()`
response yig‘ayotganda shu atributni to‘g‘ridan-to‘g‘ri o‘qiydi.

Lokal reproduksiya: actual get_relative_view, actual PatientAccess,
stub qilingan auth va bo‘sh read repositories bilan
`AttributeError: 'PatientAccess' object has no attribute 'relationship'`.
Fix: aniq response mapping; login paytidagi transient atributga tayanmaslik.

### N4 · P1 — sana kiritilgan klinik yozuv audit JSONida saqlanmaydi

Manba: `backend/app/api/profile.py:125,248,276,327`,
`backend/app/repositories/audited_repo.py:59`,
`backend/app/repositories/profile_repo.py:167,210,249`.

Pydantic model_dump odatiy Python date obyektini qaytaradi. Create auditga
data o‘zicha beriladi; update diff faqat UUIDni stringga o‘giradi. JSONB
standart serializer sanani encode qilolmaydi. Tug‘ilgan sana yoki dori
boshlangan/to‘xtagan sana kabi valid so‘rovlar commitda yiqilishi mumkin.

Lokal reproduksiya: PostgreSQL asyncpg dialectning actual JSONB bind
processorida PatientProfilePatch(birth_date=...) va
MedicationCreate(started_at=...) payloadlari TypeError berdi.
Fix: audit chegarasida rekursiv JSON moslash; create va diff bir xil yo‘l.

### N5 · P2 — profil maydonlari qabul qilinadi, ammo ORMga yozilmaydi

Manba: `backend/app/models/base.py:6`, `backend/app/schemas/profile.py`,
`backend/app/repositories/profile_repo.py`, `backend/app/models/schema.py`.

Base noma’lum keywordlarni oddiy atribut sifatida qabul qiladi. Natijada
schema/model drift konstruktor xatosi bilan ko‘rinmaydi:

| Request modeli | Mapped bo‘lmagan maydonlar |
|---|---|
| MedicationCreate | atc_code, route, stop_reason |
| AllergyCreate | noted_at |
| MeasurementCreate | glucose_mmol, note |
| AdmissionCreate | hospital_name, department, admitted_at, discharged_at, reason, reason_icd10, outcome, was_readmission, discharge_summary |

Bundan tashqari MedicationItem majburiy updated_at kutadi; PatientMedication
modelida u yo‘q. Actual ORMdan model_validate `updated_at missing` berdi.
Fix: API/ORM mosligini tekshirish, noma’lum constructor nomlarini jim yutmaslik;
DBdan qayta yuklagandan keyingi response bilan regression.

### N6 · P1 — clinician survey javobini boshqa bemor nomidan yozishi mumkin

Manba: `backend/app/services/survey_service.py:37,94`,
`backend/app/auth/clinical_scope.py:105`.

_assert_patient_scope faqat relative va patientni cheklaydi. Doctor/nurse
uchun patient access tekshiruvi yo‘q. ORM scope SELECT/UPDATE/DELETEga
qo‘llanadi, session.add orqali INSERTga emas. Boshqa bemor UUIDsi ma’lum
bo‘lsa, unga outcome/research javobi bog‘lash yo‘li ochiq. Audience ham barcha
clinicianlarga doctor va nurse surveylarini birdek qo‘shadi.

Lokal reproduksiya: nurse va ixtiyoriy patient UUID uchun scope tekshiruvi o‘tdi.
Haqiqiy DB insert bajarilmadi. Fix: submit oldidan assert_patient_access va
audienceni amaldagi rolga moslash. PG regression: ikki tenant va boshqa mahalla.

### N7 · P1 — orphan resolution tavsiya etilgan nomzodlar bilan cheklanmagan

Manba: `backend/app/services/orphan_service.py:79`,
`backend/app/api/orphans.py:72`.

Candidates endpoint cheklangan ro‘yxatni hisoblaydi, resolve esa uni
tekshirmaydi: klinikadagi boshqa bemor UUIDsini qabul qiladi. 14 kunlik yosh
chegarasi ham yo‘q. Historical assignmentni tuzatish o‘rniga to‘g‘ridan-to‘g‘ri
Reading yaratadi; monitoring consent/deceased tekshiruvi va pipeline evaluate
chaqiruvi bu yo‘lda yo‘q. Xato odamga fiziologik tarix yozilishi mumkin.

Dalil: kod tahlili. Fix: vaqt/nomzod/rozilik/lifecycle va conflict qoidalari,
audit/provenance, tranzaksion assignment/attribution va qayta baholash siyosati.

### N8 · P2 — revoked caregiverni qayta taklif qilish unique constraintga uriladi

Manba: `backend/app/services/patient_relationship_service.py:100,117`,
`backend/app/models/schema.py:187`.

invite_access faqat revoked_at=None yozuvni qidiradi, keyin yangi qator
yaratadi. DBda patient_id+account_id unconditioned unique. Revocationdan
keyingi yangi taklif mavjud eski qator bilan conflict qiladi.
Dalil: query va amaldagi metadata constraint solishtirildi; DB insert sinovi yo‘q.
Fix: access tarixini saqlagan holda qayta taklif modeli; eski tokenni yangilash
va yangidan consent/acceptance talabini regression bilan belgilash.

### N9 · P1 — bekor qilingan task ACK bilan qayta ochilishi mumkin

Manba: `backend/app/repositories/task_repo.py:138`,
`backend/app/api/tasks.py:48`, `backend/app/services/lifecycle_service.py:39`.

update_status joriy holatni tekshirmaydi. Consent/death workflow cancelled
qilgan taskga kechikkan ACK acknowledged yozadi; complete ham terminal
holatni done qiladi. Klinika a’zoligi o‘limdan keyin saqlanadi, shuning uchun
clinical scope bunday requestni o‘zi to‘xtatmaydi. SOSdagi oldingi transition
xatosiga tasklarda ham duch kelinadi.
Dalil: kod tahlili. Fix: terminal transition va lifecycle guard, atomik update;
cancel/ACK race va retry uchun PG regressiya.

### N10 · P2 — mobil doctor/patient loginidan keyingi asosiy oynada real status yo‘q

Manba: `mobile_flutter/lib/api/api_service.dart:305,353`,
`mobile_flutter/lib/screens/dashboard_screen.dart:116`.

Dashboard har rol uchun fetchPatientViewni chaqiradi; bu metod faqat relative
URLni biladi. Doctor/patient patient itemlarida caregiver accessToken bo‘sh;
metod tarmoqqa chiqmasdan offline no_data qaytaradi. Health summaryda rolga
mos endpoint tanlash bor, asosiy statusda yo‘q.
Dalil: kod tahlili. Fix: rolga mos patient/detail adapter; uch rol bo‘yicha offline
HTTP fixture testi va ko‘rinadigan real status.

### N11 · P1 — mobil bemor almashtirilganda oldingi bemor natijasi qolishi mumkin

Manba: `mobile_flutter/lib/screens/dashboard_screen.dart:108,125,181,507`.

Selection o‘zgarganda _currentPatientView tozalanmaydi. A uchun sekin request
boshlanib, B tanlansa, B javobidan keyin A javobi kelib umumiy viewni
almashtirishi mumkin. mounted tekshiruvi request patientIdsi tanlangan bemorga
mosligini tekshirmaydi. Vitals va doctor contact selectiondan ortda qoladi.
Dalil: kod tahlili; qurilmada/network fixtureda reproduksiya bajarilmadi.
Fix: request generation/patientId tekshiruvi va bemor almashganda view reset;
kechikkan A/B javoblari bilan widget regression.

### N12 · P2 — web qon bosimini boshqa maydon nomlari bilan yuboradi va o‘qiydi

Manba: `web/src/lib/family-api.ts:262`,
`web/src/features/clinic/PatientDetailPage.tsx:479`,
`backend/app/schemas/profile.py:142`.

Mijoz systolic_bp/diastolic_bp, backend sbp_mmhg/dbp_mmhg ishlatadi.
Pydantic unknown maydonlarni ignore qiladi; valid request muvaffaqiyatli
ko‘rinishi mumkin, ammo bosim yozilmaydi. Klinik UI ham boshqa nomni o‘qiydi.
Lokal reproduksiya: 180/110 input parse natijasida ikkala backend maydoni None.
Hozirgi family form asosan vazn yuboradi; BP argumentli helper yo‘li va bosimni
ko‘rsatish kontrakti buzilgan. Fix: yagona nomlar va round-trip testi.

### N13 · P2 — uzoq oflayndan keyin auto-sync tarixning bir qismini tashlab ketadi

Manba: `mobile_flutter/lib/services/health_auto_sync.dart:18,47`.

Read oynasi ko‘pi bilan 72 soat; muvaffaqiyatdan so‘ng cursor darhol nowga
o‘tadi. Masalan, yetti kun ochilmagan telefonda faqat so‘nggi uch kun o‘qilib,
oldingi to‘rt kun keyingi auto-sync oynalariga ham kirmaydi.
Dalil: kod tahlili. Fix: segmentlangan backfill va oxirgi tugallangan interval
cursori; retention sabab tarix olinmasa buni ko‘rsatish.

### N14 · P2 — obuna sanasi tugasa ham active javobi davom etadi

Manba: `backend/app/billing/service.py:78,95`,
`backend/app/services/payment_webhook_service.py:109`.

is_active faqat status satridan olinadi, trial_ends_at/period_enddan emas.
Ko‘rilgan workerlarda muddat tugaganda statusni o‘zgartirish yo‘li topilmadi.
Upgrade esa oldingi pullik muddatni checkout to‘lovidan oldin None qiladi.
Webhook subscription rejasining joriy narxiga tayanadi: oldingi checkout
to‘lovi plan o‘zgargandan keyin noto‘g‘ri bog‘lanishi/rad etilishi mumkin.
Dalil: kod tahlili. Fix: server-side effective entitlement va immutable checkout
order; renewal, pending checkout va out-of-order webhook regressiyalari.

### N15 · P2 — refresh token rotation parallel so‘rovlarda atomik emas

Manba: `backend/app/auth/service.py:400`,
`backend/app/repositories/refresh_token_repo.py:39,49`,
`web/src/lib/family-api.ts:59`.

get_valid lock olmaydi; revoke UPDATE revoked_at IS NULL shartiga ega emas.
Ikki transaction bir tokenni valid deb o‘qib, ikkalasi ham yangi juftlik olishi
mumkin. Clinic va Flutter refreshni bitta in-flight promisega birlashtiradi;
family web bunday himoyaga ega emas. Client himoyasi ham DB atomikligini
almashtirmaydi. Dalil: kod tahlili, parallel PG reproduksiya bajarilmadi.
Fix: conditional consume+RETURNING yoki row lock, natijaga qarab yangi token;
family clientda ham yagona refresh promise.

## Oldingi muammolar: hali ham amalda

1. Health-data oynasi yangi batch bilan to‘liq qayta hisoblanmaydi.
2. low_quality sample klinik Readingga kiradi.
3. responsible_clinician blocked Accountni chiqarib tashlamaydi;
   manual reassignment territory eligibilityni tekshirmaydi.
4. Telegram ACKsiz SMS xatosi notificationni delivered qilib retryni yopadi.
5. Compose default API/notifier DB roli bootstrap superuser bilan bir xil.
6. SOS terminal statusga ACK/dispatch yozish mumkin.
7. Context builderda admitted_atdan keyin Relative.is_emergency_contact va
   contact_priority ham modelda yo‘q. Birinchi atributni tuzatish bilan oqim tugamaydi.

Batafsil oldingi dalillar: `REVIEW_2026-11-08.md` va `REVIEW_2026-11-09.md`.

## Testlar nega bularni ushlamagan?

`test_field_policy.py` policy funksiyasini sinaydi, HTTP yozish yo‘li undan
foydalanishini tekshirmaydi. `test_patient_context.py` tayyor DTO yaratadi,
DBdan context builderni ishlatmaydi. Base noma’lum atributni qabul qilishi
va mocklarda mavjud bo‘lmagan atributlar borligi schema driftni yashiradi.
Eng zarur yangi regressionlar DBdan qayta yuklangan obyekt, actual HTTP
authorization va failure/retry yo‘llarini birga tekshirishi kerak.

## Tekshiruvlar va chegaralar

Shu suhbatning oldingi bosqichida, xuddi shu commit va o‘zgarmagan app kodida:
269 pytest passed, 23 skipped; Ruff, web lint va build o‘tdi. Bu bosqichda
ular takrorlanmadi. Qo‘shimcha lokal sintetik reproduksiyalar N1–N6 va N12
uchun yuqorida ko‘rsatilgan darajada bajarildi. Backenddagi class-level ORM
atribut murojaatlari AST orqali ham tekshirildi; mavjud bo‘lmagan to‘rt
murojaat profile repo va context builderda topildi. AST tekshiruv barcha
instance atributlari yoki runtime davranish to‘g‘riligini isbotlamaydi.

Yangi PostgreSQL integratsiya/RLS/migratsiya, Docker, Flutter analyze/test/APK,
iOS compile, brauzer E2E va qurilma/klinik validatsiya bajarilmadi.
Avvalgi PG testlarning superuser bilan o‘tishi cheklangan role izolyatsiyasi
isboti emas. Bu audit deploy yoki klinik foydalanishga ruxsat hisoblanmaydi.

## Tuzatish uchun ketma-ketlik

1. N1, N6, N7: haqiqiy yozish yo‘llaridagi authorization/attribution.
2. Telemetriya agregatsiyasi va sifat chegarasi.
3. N2–N5: profil, caregiver view va schema/ORM/audit round-trip.
4. Task/SOS transitionlar, eligibility va kritik xabar retry.
5. Cheklangan PostgreSQL 16 roli bilan majburiy workflow/RLS gate.
6. N10–N13: mobil rol/selection/sync va web kontraktlari.
7. N14–N15: checkout lifecycle va atomik refresh rotation.

Har birini alohida to‘liq workflow, regression va inson reviewi bilan yopish
kerak. Faqat lint yoki unit test yashilligiga tayanib yopish yetarli emas.
