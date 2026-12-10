# PCB Kartoteka Integration API v1

API предоставляет клиентской интеграции доступ к инженерному каталогу только для чтения. Администратор установки создаёт ключ на странице **API-интеграции**, выбирает область проектов и срок действия, а при необходимости отзывает его. Значение показывается при создании. Сохраните его в клиентском хранилище секретов. Полная область включает будущие проекты. Ограниченный ключ видит выбранные проекты. Машинному клиенту достаточно Bearer-аутентификации. Заголовок Origin не требуется.

[Контракт OpenAPI 3.1](../customer-openapi.json) описывает все 30 GET-операций, параметры и схемы. [Клиент Python](../pcb_client.py) использует стандартную библиотеку, проверяет TLS и отклоняет перенаправления.

В стандартной установке UI и API доступны на одном адресе сервера Compose. Для разрешённой локальной сети задайте его в `PCB_KARTOTEKA_BASE_URL`, например `http://192.168.1.20:18003`. Для Интернета и недоверенной сети используйте HTTPS с доверенным сертификатом. В примере curl читает заголовок из стандартного ввода.

```sh
printf 'Authorization: Bearer %s\n' "$PCB_KARTOTEKA_API_TOKEN" |
  curl --fail --header @- --header 'Accept: application/json' \
    "${PCB_KARTOTEKA_BASE_URL}/api/integration/v1/projects?limit=1"
```

## Подключение

Получите адрес установки и сервисный ключ у администратора. Используйте origin без префикса API и заголовки Authorization: Bearer с сервисным ключом и Accept: application/json. Пользовательский JWT браузера не является сервисным ключом.

В каталоге docs/api передайте ключ процессу через хранилище секретов в PCB_KARTOTEKA_API_TOKEN, задайте origin установки в PCB_KARTOTEKA_BASE_URL и выполните:

    python3 pcb_client.py get /projects limit=1 offset=0
    python3 pcb_client.py pages /projects

В Windows используйте python и задайте переменную origin способом вашей оболочки. PCB_KARTOTEKA_TIMEOUT — положительный таймаут в секундах, по умолчанию 15. PCB_KARTOTEKA_PAGE_SIZE — размер страницы от 1 до 200, по умолчанию 100. PCB_KARTOTEKA_RETRIES — число повторов от 0 до 5, по умолчанию 2. Пример клиента поддерживает HTTPS и loopback HTTP. Для разрешённого организацией HTTP в локальной сети используйте подходящий HTTP-клиент с тем же контрактом. При интерактивном запуске без переменной токена программа запросит ключ со скрытым вводом.

    from pcb_client import Client
    client = Client()
    for project in client.rows("/projects"):
        print(project["id"], project["number"], project["name"])

Не включайте ключи в исходный код, журналы, трассировки и аргументы команд. Первый ответ списка содержит api_version, items, total, limit, offset. Отдельная карточка может не содержать api_version. Пустой список допустим.


### HTTP-запрос из POSIX shell

Хранилище секретов передаёт ключ процессу. Задайте HTTPS origin вашей установки. Пример передаёт заголовок через стандартный ввод. Выключите трассировку команд.

~~~sh
export PCB_KARTOTEKA_BASE_URL='https://kartoteka.example.invalid'
(
  set +x
  LC_ALL=C
  export LC_ALL
  case "${PCB_KARTOTEKA_API_TOKEN-}" in
    ''|*[!A-Za-z0-9._~+/=-]*) printf '%s\n' 'Missing or invalid key' >&2; exit 2 ;;
  esac
  printf 'Authorization: Bearer %s\n' "$PCB_KARTOTEKA_API_TOKEN" |
    curl --disable --proto '=https' --silent --show-error --fail --max-time 20 \
      --header @- --header 'Accept: application/json' \
      "$PCB_KARTOTEKA_BASE_URL/api/integration/v1/projects?limit=1&offset=0"
)
~~~

Используйте типизированные UUID, полученные из ответов вашей установки. Например, состав номерного исполнения сборки доступен по /assembly-executions/{execution_id}/composition, а прямое применение платы по /where-used/board/{board_id}. Допустимые типы object_type приведены в OpenAPI.
## Инженерная модель

**Исполнение** — инженерный вариант конструкции или комплектации. Один и тот же вариант можно выбрать в нескольких позициях. Он не идентифицирует изготовленный физический экземпляр, серийный номер или запуск программы.

| Объект | Устойчивый адрес в пределах установки | Что хранить у потребителя |
|---|---|---|
| Проект | `project.id` (UUID) | Числовой `number` и название как атрибуты |
| Логическая плата (семейство) | Пара `(project_id, board_number)` | Отдельного UUID у семейства нет. Пара объединяет его неудалённые ревизии |
| Ревизия платы | `board.id` (UUID), на него ссылается `board_id` | Числовой `revision` внутри семейства и отображаемые обозначения этой ревизии |
| Базовый вариант платы | `(board_id, execution_number=0)` | В списке вариантов `id: null`, обозначение без суффикса `-00` |
| Номерной вариант платы | UUID исполнения и родительский `board_id` | Номер имеет смысл внутри конкретной ревизии. Для надписи используйте готовое `designation` |
| Сборка, комплекс, деталь | UUID соответствующей записи реестра `CatalogEntry.id` | `entity_type`, проект и тип ссылки. Для детали доступны реестр и прямое применение |
| Изделие | `CatalogProduct.id` | Необязательный `registry_entry_id` ведёт к отдельной записи реестра. В обратную сторону используется `CatalogEntry.product_id` |
| Запись реестра платы | `CatalogEntry.id` | Связь `board_id` ведёт к ревизии; сама запись имеет собственный UUID |
| Сохранённое исполнение сборки или изделия | `CatalogExecution.id` | `entry_id` ведёт к записи реестра. Для изделий сначала найдите `registry_entry_id`. Выдача содержит сохранённые записи, включая номер 0 там, где он существует |
| Обозначение ЕСКД | `CatalogDesignation.id` | `entry_id` определяет владельца, `code` и готовое `designation` хранятся строками |
| Вхождение в состав | `relation` и непрозрачная строка `position_id` в контексте родителя и исполнения | Компонент имеет отдельные `id` и `execution_id`. Несколько строк могут ссылаться на один компонент |

UUID относятся к установке. Для нескольких установок включайте в локальный ключ идентификатор источника. Названия, номера на чертеже и обозначения могут меняться. Не преобразуйте строки с ведущими нулями в числа. Числа JSON (`board_number`, `revision`, `execution_number`, количества) храните числами.

### Обозначения и описания

Считывайте карточку **конкретной ревизии**. При эскизной нумерации обозначения сборки и голой платы отражают номер проекта, платы и ревизии. При переводе в ЕСКД связанная ревизия может получить новое обозначение, а историческая — сохранить эскизное. Запись семейства или реестра не заменяет обозначения другой ревизии. В `assembly_designation` и `pcb_designation` возвращаются вычисленные значения. Явно сохранённое обозначение текстолита имеет приоритет. Для строгого ЕСКД сборки без присвоенного текстолита `pcb_designation` равно `null`. Для эскизов и прежних форматов действуют правила формирования отображаемой строки. Надёжнее хранить ответ буквально.

`comment` — общее примечание ревизии. `initial_execution_description` — описание только её базы. У номерного варианта своё `description`. Даже если общее примечание заполнено, пустое или отсутствующее описание базы не следует дополнять им. Сохранённое исполнение реестровой записи имеет собственные `name` и `comment`. Для номера 1 отображается суффикс `-01`, для базы — строка без `-00`.

### Какие связи можно восстановить

| `relation` | Семантика одного вхождения | Исполнение и количество |
|---|---|---|
| `assembly_position` | Прямая позиция сборки, плата конкретной ревизии или вложенная сборка | `parent.execution_id` определяет, чей состав прочитан. `component.execution_id` определяет выбранное исполнение установленного компонента. Число `quantity` — количество единиц в этой позиции одной родительской сборки |
| `legacy_assembly_board` | Прежняя связь членства платы в сборке | Доступна в базовом составе при отсутствии представляющей эту пару явной позиции. Ссылается на базовый вариант платы. Количество берётся из связи. `position_id` может иметь формат `<UUID сборки>:<UUID ревизии>` |
| `product_board` | Прямая позиция платы в изделии | Известна выбранная ревизия, возможно выбрано номерное исполнение платы. Количество хранится. Исполнение изделия-родителя эта связь не задаёт |
| `eskd_parent` | Родитель и дочерняя запись в иерархии реестра, в том числе связи комплексов и изделий | Количество и выбор исполнения с обеих сторон не хранятся. `quantity`, `execution_id` и `execution_number` здесь могут быть `null`. `position_id` — идентификатор дочерней записи; `component.id` может вести уже к инженерному объекту |

Запрос базового состава сборки выполняется без `execution_id`. Запрос с UUID исполнения возвращает самостоятельный эффективный набор его позиций с выбранными компонентами и количествами. Отсутствующие строки не наследуйте в клиенте из ответа базы. Совместимые старые связи базы и дочерние записи реестра не добавляются поверх снимка номерного состава. В базовой выдаче и Where Used API уже подавляет представления одной связи: например, членство сборка—плата при наличии явной позиции той же пары, а также родительскую запись платы при соответствующем явном членстве. У изделия реестровое зеркало базовой платы подавляется при явной связи с базой этой платы. Сохраняйте все **оставшиеся** вхождения. Дедупликация по одному `component.id` уничтожит реальные повторы.

У комплекса нет исполнений. Для изделия можно прочитать исполнения, но отдельного состава по исполнению изделия в v1 нет. Иерархия реестра связывает **объекты**, в том числе изделие со сборкой и комплекс с изделием; из неё нельзя вывести исполнение компонента. При обходе можно отдельно показать базовый состав такой сборки для справки. Пометьте этот переход как исследование базы при *неизвестном выборе*, не как выбор базы конструктором.

`position` — порядковое значение только там, где оно хранится. У проектно-ограниченного ключа оно **всегда `null`**; сохраняйте `position_id`. Для известной базы платы или сборки обычно видны `execution_id: null` и `execution_number: 0`. Пара `null, null` означает отсутствие сохранённого выбора. Нулевая позиционная потребность (`quantity: 0`) оставляет вхождение в составе и отличается от отсутствующей строки. Для неизвестного количества сохраняйте `null`, в том числе в итогах по пути. Каждая строка Where Used описывает одно прямое вхождение. Чтобы подняться ещё на один уровень, запросите Where Used для найденного родителя.



## Страницы, ограничения и ошибки

Параметр limit принимает 1–200, по умолчанию 100. offset принимает 0–1 000 000, по умолчанию 0. Продолжайте с offset + len(items) до достижения total или пустой страницы. Каждый запрос читает отдельный снимок, поэтому при параллельных изменениях границы страниц могут сдвигаться.

Для каждого ключа и маршрута приложение обычно допускает 120 запросов в минуту в рамках одного процесса. Три операции экспорта ограничены 30 запросами в минуту. Стандартный шлюз дополнительно допускает 20 запросов API в секунду с одного IP и всплеск 40. Ограничивайте параллельность и учитывайте Retry-After. Аудит по умолчанию хранится 90 дней. Если запись аудита недоступна, API может вернуть 503. При повторении передайте администратору маршрут, время и статус без ключей и заголовков.

| Статус | Действие |
|---|---|
| 200 и пустой items | Нет доступных совпадений или offset за концом списка. |
| 401 | Ключ отсутствует, недействителен, истёк, отозван либо использован JWT браузера. Получите действующий ключ. |
| 404 | Объект отсутствует либо недоступен. Проверьте тип UUID и доступ к проекту. |
| 405 | Для перечисленных операций используйте GET. |
| 413 | Превышен предел экспорта проекта. Экспорт плат допускает 10 000 ревизий и 20 000 суммарных строк ревизий и исполнений. Экспорт каталога проекта допускает 10 000 записей реестра, изделий и сохранённых исполнений. Используйте постраничные ресурсы. |
| 422 | Исправьте UUID, тип, диапазон или фильтр. |
| 429 | Превышен лимит частоты. Учитывайте Retry-After и снизьте интенсивность. |
| 500, 502, 503, 504 | Повторите идемпотентный GET ограниченное число раз. Если ошибка сохраняется, обратитесь к администратору. |

Клиент выполняет не более 5 повторов и учитывает числовой Retry-After до 60 секунд. При большем или некорректном значении он останавливается. Ошибки TLS, DNS и сети являются ошибками транспорта. Отклоняйте неполный JSON и неожиданное перенаправление. Не передавайте ключ другому origin.

## Операции

Все пути выполняются методом GET. Спецификация OpenAPI определяет допустимые фильтры, типы идентификаторов и схемы.

| Путь | ID операции |
|---|---|
| /api/integration/v1/projects | list_projects_api_integration_v1_projects_get |
| /api/integration/v1/projects/{project_id} | get_project_api_integration_v1_projects__project_id__get |
| /api/integration/v1/boards | list_boards_api_integration_v1_boards_get |
| /api/integration/v1/boards/{board_id} | get_board_api_integration_v1_boards__board_id__get |
| /api/integration/v1/projects/{project_id}/boards | list_project_boards_api_integration_v1_projects__project_id__boards_get |
| /api/integration/v1/projects/{project_id}/export | export_project_api_integration_v1_projects__project_id__export_get |
| /api/integration/v1/projects/{project_id}/board-families | list_board_families_api_integration_v1_projects__project_id__board_families_get |
| /api/integration/v1/projects/{project_id}/board-families/{board_number} | list_family_revisions_api_integration_v1_projects__project_id__board_families__board_number__get |
| /api/integration/v1/boards/{board_id}/executions | list_board_executions_api_integration_v1_boards__board_id__executions_get |
| /api/integration/v1/assemblies | list_assemblies_api_integration_v1_assemblies_get |
| /api/integration/v1/assemblies/{object_id} | get_assemblies_api_integration_v1_assemblies__object_id__get |
| /api/integration/v1/products | list_products_api_integration_v1_products_get |
| /api/integration/v1/products/{object_id} | get_products_api_integration_v1_products__object_id__get |
| /api/integration/v1/complexes | list_complexes_api_integration_v1_complexes_get |
| /api/integration/v1/complexes/{object_id} | get_complexes_api_integration_v1_complexes__object_id__get |
| /api/integration/v1/eskd/entries | list_eskd_entries_api_integration_v1_eskd_entries_get |
| /api/integration/v1/eskd/entries/{object_id} | get_eskd_entries_api_integration_v1_eskd_entries__object_id__get |
| /api/integration/v1/eskd/designations | list_designations_api_integration_v1_eskd_designations_get |
| /api/integration/v1/eskd/designations/{designation_id} | get_designation_api_integration_v1_eskd_designations__designation_id__get |
| /api/integration/v1/assembly-executions | list_assembly_executions_api_integration_v1_assembly_executions_get |
| /api/integration/v1/assembly-executions/{execution_id} | get_assembly_executions_api_integration_v1_assembly_executions__execution_id__get |
| /api/integration/v1/product-executions | list_product_executions_api_integration_v1_product_executions_get |
| /api/integration/v1/product-executions/{execution_id} | get_product_executions_api_integration_v1_product_executions__execution_id__get |
| /api/integration/v1/catalog/projects/{project_id}/export | project_catalog_index_api_integration_v1_catalog_projects__project_id__export_get |
| /api/integration/v1/catalog/objects/{kind}/{object_id}/export | object_catalog_index_api_integration_v1_catalog_objects__kind___object_id__export_get |
| /api/integration/v1/assemblies/{assembly_id}/composition | assembly_composition_api_integration_v1_assemblies__assembly_id__composition_get |
| /api/integration/v1/assembly-executions/{execution_id}/composition | assembly_execution_composition_api_integration_v1_assembly_executions__execution_id__composition_get |
| /api/integration/v1/products/{product_id}/composition | product_composition_api_integration_v1_products__product_id__composition_get |
| /api/integration/v1/complexes/{complex_id}/composition | complex_composition_api_integration_v1_complexes__complex_id__composition_get |
| /api/integration/v1/where-used/{object_type}/{object_id} | where_used_api_integration_v1_where_used__object_type___object_id__get |
