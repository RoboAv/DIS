"""Build chapter 6 evidence from the populated PostgreSQL demonstration database."""

import argparse
import csv
import io
import os
import re
import subprocess
import textwrap
from collections import defaultdict
from graphlib import TopologicalSorter
from pathlib import Path

import matplotlib

matplotlib.use('Agg')
import matplotlib.pyplot as plt
from PIL import Image, ImageDraw, ImageFont


HERE = Path(__file__).resolve().parent
DOCS = HERE.parents[1] / 'docs'
FIGURES = DOCS / 'figures'

GROUPS = {
    'parties': ('Стороны и владение', 'natural_person legal_entity participation ownership consent'),
    'applications': ('Заявки и условия', 'application credit_terms application_channel assessment_purpose currency corporate_approval collateral'),
    'checks': ('Проверки и заключения', 'mandatory_check conclusion check_document interim_result check_type user_account'),
    'indicators': ('Отчётность и показатели', 'financial_statement indicator indicator_assessment'),
}

# Mid/max from §3.3. Rows for files, interim results and users are project assumptions.
VOLUMES = {
    'legal_entity': (15000, 40000), 'natural_person': (25000, 70000),
    'participation': (37500, 100000), 'ownership': (6000, 16000), 'consent': (30000, 80000),
    'credit_terms': (9000, 24000), 'application': (45000, 120000),
    'mandatory_check': (225000, 600000), 'financial_statement': (30000, 80000),
    'indicator': (200000, 530000), 'indicator_assessment': (180000, 480000),
    'corporate_approval': (6750, 18000), 'collateral': (18000, 48000),
    'conclusion': (40500, 108000), 'check_document': (33750, 90000),
    'interim_result': (22500, 60000), 'user_account': (6500, 18000),
    'application_channel': (3, 3), 'assessment_purpose': (4, 4),
    'check_type': (6, 6), 'currency': (3, 3),
}

SAMPLE_FIELDS = {
    'natural_person': 'id, last_name, first_name, passport_series, passport_number',
    'legal_entity': 'id, name, tin, ogrn, status',
    'participation': 'id, person_id, legal_entity_id, role, ownership_share',
    'ownership': 'id, owner_id, owned_entity_id, share',
    'consent': 'id, person_id, legal_entity_id, valid_until, status',
    'financial_statement': 'id, legal_entity_id, currency_code, period_start, period_end',
    'indicator': 'id, financial_statement_id, kind, value',
    'application': 'id, legal_entity_id, credit_terms_id, number, status',
    'credit_terms': 'id, product, currency_code, amount_limit',
    'indicator_assessment': 'id, indicator_id, application_id, weight, outcome',
    'corporate_approval': 'id, application_id, decision_on, approved_amount',
    'collateral': 'id, application_id, kind, appraised_value',
    'conclusion': 'id, application_id, result, risk_level, valid_until',
    'mandatory_check': 'id, application_id, consent_id, type_code, result',
    'check_document': 'id, mandatory_check_id, storage_key, document_date',
    'interim_result': 'id, mandatory_check_id, author_id, recorded_on',
    'user_account': 'id, login, role, status',
}

TABLE_DESCRIPTIONS = {
    'application_channel': 'Каналы подачи заявок',
    'legal_entity': 'Карточки юридических лиц',
    'assessment_purpose': 'Цели проверки',
    'check_type': 'Виды обязательных проверок',
    'natural_person': 'Карточки физических лиц',
    'currency': 'Справочник валют',
    'user_account': 'Учётные записи пользователей',
    'ownership': 'Доли владения организаций',
    'consent': 'Согласия на обработку сведений',
    'participation': 'Участие физических лиц в организациях',
    'credit_terms': 'Редакции условий кредитования',
    'financial_statement': 'Финансовая отчётность организаций',
    'application': 'Заявки на кредитование',
    'indicator': 'Финансовые и внешние показатели',
    'collateral': 'Предметы обеспечения и их оценка',
    'conclusion': 'Заключения по заявкам',
    'corporate_approval': 'Корпоративные решения по сделкам',
    'mandatory_check': 'Обязательные проверки заявок',
    'indicator_assessment': 'Оценки показателей по заявкам',
    'check_document': 'Метаданные документов проверки',
    'interim_result': 'Промежуточные результаты проверок',
}


class Database:
    def __init__(self, psql):
        self.psql = Path(psql)

    def run(self, executable, *args):
        return subprocess.check_output(
            [str(executable), *args], encoding='utf-8',
            env={**os.environ, 'PGCLIENTENCODING': 'UTF8'},
        )

    def select(self, sql):
        output = self.run(self.psql, '-X', '-q', '--csv', '-P', 'null=NULL', '-v', 'ON_ERROR_STOP=1', '-c', sql)
        return list(csv.reader(io.StringIO(output)))

    def rows(self, sql):
        return self.select(sql)[1:]

    def dump(self):
        suffix = self.psql.suffix if self.psql.suffix == '.exe' else ''
        return self.run(self.psql.with_name('pg_dump' + suffix), '--schema-only', '--schema=public',
                        '--no-owner', '--no-privileges', '--no-comments')


def write_csv(name, header, rows):
    with (HERE / name).open('w', encoding='utf-8-sig', newline='') as stream:
        writer = csv.writer(stream, delimiter=';')
        writer.writerow(header)
        writer.writerows(rows)


def write_text(path, value):
    path.write_text(value, encoding='utf-8', newline='\n')


def result_image(name, blocks, font_path):
    """Present PostgreSQL result rows in a legible, compact terminal-style table."""
    font = ImageFont.truetype(font_path, 22)
    step = 32
    advance = font.getlength('0')
    prepared = []
    for title, table in blocks:
        if len(table) == 2 and len('  '.join(table[0])) > 90:
            # A wide, single-row card reads better as a list of attributes.
            table = [['Атрибут', 'Значение'], *zip(*table, strict=True)]
        columns = list(zip(*table, strict=True))
        widths = [min(30, max(map(len, col))) for col in columns]
        lines = []
        for i, row in enumerate(table):
            cells = [textwrap.wrap(value, width) or [''] for value, width in zip(row, widths, strict=True)]
            height = max(map(len, cells))
            for j in range(height):
                lines.append(('  '.join((cell[j] if j < len(cell) else '').ljust(width)
                                        for cell, width in zip(cells, widths, strict=True)).rstrip(), i == 0))
        prepared.append((title, lines))
    chars = max(len(line) for title, rows in prepared for line in [title, *(value for value, _ in rows)])
    height = 22 + sum((len(rows) + 2) * step for _, rows in prepared)
    image = Image.new('RGB', (max(460, round(chars * advance) + 48), height), '#F2F5F8')
    draw = ImageDraw.Draw(image)
    y = 16
    for title, rows in prepared:
        draw.rectangle((0, y - 5, image.width, y + 26), fill='#DCE7F0')
        draw.text((24, y), title, font=font, fill='#143651')
        y += step
        for line, header in rows:
            draw.text((24, y), line, font=font, fill='#245879' if header else '#122431')
            y += step
        y += step
    image.save(FIGURES / f'{name}.png', dpi=(180, 180))


def table_listings():
    source = (HERE / 'physical_schema.sql').read_text(encoding='utf-8')
    blocks = []
    for match in re.finditer(r'^CREATE TABLE public\.(\w+) \(.*?^\);', source, re.M | re.S):
        name = match[1]
        if name == 'application':
            continue  # Listed in section 6.4.
        if name in {'natural_person', 'consent', 'financial_statement', 'conclusion', 'indicator_assessment'}:
            blocks.append(r'\clearpage')
        blocks.extend([r'\begin{lstlisting}', match[0], r'\end{lstlisting}'])
    write_text(DOCS / 'razdely' / 'validation_tables.tex', '\n'.join(blocks) + '\n')


def query_results(db, font):
    source = (HERE / 'validation_queries.sql').read_text(encoding='utf-8')
    parts = re.split(r'^-- \[(\d\d[a-z]?)\] (.+)\n', source, flags=re.MULTILINE)
    results = defaultdict(list)
    code = []
    for key, title, query in zip(parts[1::3], parts[2::3], parts[3::3], strict=True):
        results[int(key[:2])].append((title, db.select(query.strip())))
        if key[-1].isdigit() or key.endswith('a'):
            code.append((int(key[:2]), []))
        code[-1][1].append(query.strip())
    months = ['Янв', 'Фев', 'Мар', 'Апр', 'Май', 'Июн', 'Июл', 'Авг', 'Сен', 'Окт', 'Ноя', 'Дек']
    values = [[0] * 12 for _ in range(7)]
    for month, weekday, count in results[7][0][1][1:]:
        values[int(weekday) - 1][int(month) - 1] = int(count)
    weekdays = ['Пн', 'Вт', 'Ср', 'Чт', 'Пт', 'Сб', 'Вс']
    for number, blocks in results.items():
        if number == 7:
            blocks = [('Результат PostgreSQL, свод по месяцам', [['День', *months],
                       *[[day, *map(str, amounts)] for day, amounts in zip(weekdays, values, strict=True)]])]
        result_image(f'validation_query_{number:02}', blocks, font)
    main_query, appendix = [], []
    titles = {1: 'Организация и её участники', 3: 'Цепочка владения и косвенные доли',
              4: 'Проверка решения по заявке ЗАЯВ-010'}
    for number, queries in code:
        latex = main_query if number == 3 else appendix
        if number in (4, 5, 7, 9):
            latex.append(r'\clearpage')
        title = titles.get(number, results[number][0][0])
        latex.append(f'\\noindent\\textbf{{Запрос {number}. {title}.}}\\par\\nopagebreak\n')
        for query in queries:
            latex.append('\\begin{lstlisting}[language=SQL,basicstyle=\\ttfamily\\footnotesize]\n'
                         + query + '\n\\end{lstlisting}\n')
        width = r'0.76\linewidth' if number in {5, 8, 10} else r'\linewidth'
        latex.append('\\begin{figure}[H]\n\\centering\n'
                     f'\\includegraphics[width={width},height=0.43\\textheight,keepaspectratio]'
                     f'{{validation_query_{number:02}.png}}\n'
                     f'\\caption{{{title}}}\n'
                     f'\\label{{fig:validation-query-{number}}}\n\\end{{figure}}\n')
    write_text(DOCS / 'razdely' / 'validation_query_3.tex', '\n'.join(main_query))
    write_text(DOCS / 'razdely' / 'validation_query_results.tex', '\n'.join(appendix))
    plot_reports(results, weekdays, months, values)


def plot_reports(results, weekdays, months, values):
    plt.rcParams.update({'font.size': 11, 'axes.spines.top': False, 'axes.spines.right': False,
                         'axes.labelcolor': '#233D55', 'text.color': '#233D55'})

    def save(figure, number):
        figure.savefig(FIGURES / f'validation_report_{number:02}.png', dpi=200, bbox_inches='tight', pad_inches=0.16)
        plt.close(figure)

    figure, axis = plt.subplots(figsize=(6, 3))
    conclusions = [int(row[1]) for row in results[5][0][1][1:]]
    wedges, _, labels = axis.pie(conclusions, autopct='%1.1f%%', startangle=90,
                                colors=['#39749E', '#317D69', '#99543F'])
    for label in labels:
        label.set_color('white')
    axis.legend(wedges, [f'{label} ({count})' for label, count in zip(
        ['Одобрено', 'С условиями', 'Отказано'], conclusions, strict=True)],
        loc='center left', bbox_to_anchor=(0.95, 0.5), frameon=False)
    save(figure, 5)

    figure, axes = plt.subplots(1, 2, figsize=(7.8, 3), width_ratios=[2.6, 1], layout='constrained')
    amounts = results[6][0][1][1:]
    for axis, currency, unit, divisor in zip(axes, ['RUB', 'USD'], ['млн ₽', 'тыс. $'], [1e6, 1e3], strict=True):
        selected = [(name, float(amount) / divisor) for name, code, amount in amounts if code == currency]
        bars = axis.barh([name for name, _ in selected], [value for _, value in selected], color='#39749E')
        axis.bar_label(bars, labels=[f'{v:g}'.replace('.', ',') for _, v in selected], padding=4)
        axis.set_xlim(0, max(value for _, value in selected) * 1.27)
        axis.set_xlabel(unit)
        axis.invert_yaxis()
    save(figure, 6)

    figure, axis = plt.subplots(figsize=(7.5, 3.9), layout='constrained')
    # Do not present the months after the last demo application as observed months.
    last = max(i for i, col in enumerate(zip(*values), 1) if any(col))
    months = months[:last]
    values = [row[:last] for row in values]
    highest = max(map(max, values))
    matrix = axis.imshow(values, cmap='Blues', vmin=0, vmax=highest, aspect='auto')
    axis.set_xticks(range(len(months)), months)
    axis.set_yticks(range(len(weekdays)), weekdays)
    axis.set_xlabel('Месяц подачи')
    axis.set_ylabel('День недели')
    figure.colorbar(matrix, ax=axis, label='Число заявок', ticks=list(range(highest + 1)))
    for i, row in enumerate(values):
        for j, count in enumerate(row):
            axis.text(j, i, str(count), ha='center', va='center', color='white' if count >= highest * .75 else '#233D55')
    save(figure, 7)

    for number, xlabel in [(8, 'Число заявок'), (9, 'Среднее число проверок на заявку')]:
        figure, axis = plt.subplots(figsize=(7, 2.85), layout='constrained')
        rows = results[number][0][1][1:]
        counts = [float(row[2]) for row in rows]
        bars = axis.barh([row[1].capitalize() for row in rows], counts, color='#39749E')
        axis.bar_label(bars, labels=[row[2].replace('.', ',') for row in rows], padding=5)
        axis.set_xlim(0, max(counts) * 1.2)
        axis.set_xlabel(xlabel)
        axis.invert_yaxis()
        save(figure, number)


def physical_ddl(dump, foreign, tables):
    """Move pg_dump's named keys inside CREATE TABLE in parent-first order."""
    entries = re.findall(r'(?ms)^(?:CREATE (?:TYPE|TABLE|INDEX) |ALTER TABLE ONLY ).*?;[ \t]*$', dump)
    definitions, constraints = {}, defaultdict(list)
    types, indexes = [], []
    for entry in entries:
        if entry.startswith('CREATE TYPE'):
            types.append(entry.replace('\n    ', ' ').replace('\n);', ');'))
        elif entry.startswith('CREATE INDEX'):
            indexes.append(entry)
        elif entry.startswith('CREATE TABLE'):
            definitions[entry.split()[2]] = entry.removesuffix('\n);')
        else:
            target, key = entry.split('\n    ADD ')
            constraints[target.split()[-1]].append(key.removesuffix(';'))
    order = TopologicalSorter()
    for table in tables:
        order.add(table, *(parent for child, _, parent, _, _ in foreign if child == table))
    ddl = [*types]
    for table in order.static_order():
        name = 'public.' + table
        keys = [k.replace(' FOREIGN KEY ', '\n        FOREIGN KEY ') for k in constraints[name]]
        definition = ',\n    '.join([definitions[name], *keys]) + '\n);'
        description = TABLE_DESCRIPTIONS.get(table)
        ddl.append(f'-- {description}\n{definition}' if description else definition)
    return '\n\n'.join([*ddl, *indexes])


def schema_and_samples(db, font):
    columns = db.rows('''
        SELECT c.relname, a.attname, format_type(a.atttypid, a.atttypmod), a.attnotnull
        FROM pg_class c JOIN pg_namespace n ON n.oid = c.relnamespace
        JOIN pg_attribute a ON a.attrelid = c.oid
        WHERE n.nspname = 'public' AND c.relkind = 'r' AND a.attnum > 0 AND NOT a.attisdropped
        ORDER BY c.relname, a.attnum''')
    foreign = db.rows('''
        SELECT c.relname, a.attname, parent.relname, p.attname, a.attnotnull
        FROM pg_constraint k JOIN pg_class c ON c.oid = k.conrelid
        JOIN pg_class parent ON parent.oid = k.confrelid
        JOIN pg_attribute a ON a.attrelid = c.oid AND a.attnum = k.conkey[1]
        JOIN pg_attribute p ON p.attrelid = parent.oid AND p.attnum = k.confkey[1]
        WHERE k.contype = 'f' AND k.connamespace = 'public'::regnamespace
        ORDER BY c.relname, a.attname''')
    unique = db.rows('''
        SELECT c.relname, a.attname, k.contype
        FROM pg_constraint k JOIN pg_class c ON c.oid = k.conrelid
        JOIN pg_attribute a ON a.attrelid = c.oid AND a.attnum = k.conkey[1]
        WHERE k.contype IN ('p','u') AND k.connamespace = 'public'::regnamespace AND cardinality(k.conkey) = 1''')
    keys = {(table, column): 'PK' if flag == 'p' else 'UNIQUE' for table, column, flag in unique}
    refs = {(table, column): f'{parent}.{field}' for table, column, parent, field, _ in foreign}
    key_flags = {}
    by_table = defaultdict(list)
    for table, column, dtype, required in columns:
        field = (table, column)
        flags = ' / '.join(filter(None, [keys.get(field), 'FK' if field in refs else '']))
        key_flags[field] = flags
        diagram_flags = flags or ('NULL' if required == 'f' else '')
        by_table[table].append((column, dtype, diagram_flags))
    examples = {}
    for table, attributes in by_table.items():
        fields = [column for column, _, _ in attributes]
        values = db.rows('SELECT ' + ', '.join(f'min("{column}"::text)' for column in fields)
                         + f' FROM public.{table}')[0]
        examples[table] = dict(zip(fields, values, strict=True))
    mapping = []
    for table, column, dtype, required in columns:
        source = 'reference_values.sql' if table not in SAMPLE_FIELDS else 'load_demo.sql'
        source_field = refs.get((table, column), f'{table}.{column} в сценарии')
        mapping.append((table, column, dtype, key_flags[table, column], refs.get((table, column), ''),
                        'да' if required == 'f' else 'нет', 'без DEFAULT', 'NULL' if required == 'f' else 'отклонение строки',
                        examples[table][column], source, 'public', source_field, dtype))
    write_csv('etl_attributes.csv', ['Таблица', 'Атрибут', 'Тип и точность', 'Ключ', 'Ссылка', 'NULL',
                                    'По умолчанию', 'Неизвестное значение', 'Пример', 'Источник',
                                    'Схема приёмника', 'Поле или выражение источника', 'Тип после приведения'], mapping)

    puml = []
    for group, (_, names) in GROUPS.items():
        tables = names.split()
        connections = [row for row in foreign if row[0] in tables]
        external = sorted({row[2] for row in connections} - set(tables))
        puml.append(f'''@startuml validation_physical_{group}
!pragma layout elk
top to bottom direction
hide circle
hide empty members
skinparam defaultFontName Segoe UI
skinparam defaultFontSize 15
skinparam dpi 192
skinparam shadowing false
skinparam classBackgroundColor #F1F6FA
skinparam classBorderColor #40566B
skinparam ArrowColor #40566B''')
        for table in [*tables, *external]:
            puml.append(f'entity "{table}" as {table}' + (' #E3E9EE' if table in external else '') + ' {')
            for column, dtype, flags in by_table[table]:
                if table in tables or flags == 'PK':
                    puml.append(f'  {column} : {dtype}' + (f' [{flags}]' if flags else ''))
            if table in external:
                puml.append('  ...')
            puml.append('}')
        for table, column, parent, _, required in connections:
            cardinality = '1' if required == 't' else '0..1'
            puml.append(f'{parent} "{cardinality}" -- "0..*" {table} : {column}')
        puml.append('@enduml\n')
    write_text(HERE.parent / 'plantuml' / 'validation_physical.puml', '\n'.join(puml))

    counts = {}
    for table in by_table:
        counts[table] = int(db.rows(f'SELECT count(*) FROM public.{table}')[0][0])
    listing = [['Таблица', 'Строк', 'Таблица', 'Строк']]
    names = sorted(counts)
    split = (len(names) + 1) // 2
    for i, first in enumerate(names[:split]):
        second = names[i + split] if i + split < len(names) else ''
        listing.append([first, str(counts[first]), second, str(counts[second]) if second else ''])
    result_image('validation_tables', [('Таблицы public, PostgreSQL', listing)], font)
    for group, (title, names) in GROUPS.items():
        blocks = []
        for table in names.split():
            fields = SAMPLE_FIELDS.get(table, 'code, name')
            sample = db.select(f'SELECT {fields} FROM public.{table} ORDER BY 1 LIMIT 2')
            blocks.append((f'{table}  |  строк: {counts[table]}', sample))
        result_image(f'validation_sample_{group}', blocks, font)

    ddl = physical_ddl(db.dump(), foreign, by_table)
    write_text(HERE / 'physical_schema.sql', '-- PostgreSQL physical schema exported from validation_credit.\n\n'
               + ddl + '\n')
    return columns, counts


def sizes(db, columns, counts):
    block_size = int(db.rows('SHOW block_size')[0][0])
    attribute_rows = []
    widths = defaultdict(dict)
    fields = defaultdict(list)
    for table, field, _, _ in columns:
        fields[table].append(field)
    measured = {}
    for table, names in fields.items():
        aggregates = ', '.join(f'coalesce({aggregate}(pg_column_size("{field}")), 0)'
                               for field in names for aggregate in ('min', 'max'))
        values = db.rows(f'SELECT {aggregates} FROM public.{table}')[0]
        measured[table] = dict(zip(names, zip(values[::2], values[1::2], strict=True), strict=True))
    for table, field, dtype, required in columns:
        field_low, field_high = measured[table][field]
        upper = int(field_high)
        lower = int(field_low) if required == 't' else 0
        widths[table][field] = (lower, upper)
        mid, high = VOLUMES[table]
        attribute_rows.append((table, field, dtype, lower, upper, mid, high, lower * mid, upper * high))
    write_csv('attribute_sizes.csv', ['Таблица', 'Атрибут', 'Тип', 'Мин. байт', 'Макс. байт', 'Строк mid',
                                    'Строк max', 'Объём mid, Б', 'Объём max, Б'], attribute_rows)

    files = db.rows('''
        WITH regular AS (
            SELECT oid, relname, reltoastrelid FROM pg_class
            WHERE relnamespace = 'public'::regnamespace AND relkind = 'r'
        ), objects AS (
            SELECT oid, relname AS owner, 'table' AS kind, '' AS fields FROM regular
            UNION ALL
            SELECT i.indexrelid, r.relname, 'index',
                   (SELECT string_agg(a.attname, ',') FROM pg_attribute a
                    WHERE a.attrelid = i.indrelid AND a.attnum = ANY(i.indkey))
            FROM regular r JOIN pg_index i ON i.indrelid = r.oid
            UNION ALL
            SELECT reltoastrelid, relname, 'toast', '' FROM regular WHERE reltoastrelid <> 0
            UNION ALL
            SELECT i.indexrelid, r.relname, 'toast_index', ''
            FROM regular r JOIN pg_index i ON i.indrelid = r.reltoastrelid
        )
        SELECT owner, c.relname, kind, fields, pg_relation_filepath(c.oid),
               pg_relation_size(c.oid, 'main'), pg_relation_size(c.oid, 'fsm'), pg_relation_size(c.oid, 'vm')
        FROM objects o JOIN pg_class c USING (oid) ORDER BY owner, kind, c.relname''')
    projected = defaultdict(lambda: [0, 0, 0])
    file_rows = []
    for owner, name, kind, fields, path, *sample in files:
        data_width = widths[owner]
        estimates = []
        for scenario, utilization in enumerate((90, 75)):
            count = VOLUMES[owner][scenario]
            if kind == 'table':
                row_size = 48 + sum(pair[scenario] for pair in data_width.values())
                per_page = max(1, ((block_size - 24) * utilization // 100) // row_size)
                estimates.append((count + per_page - 1) // per_page)
            elif kind == 'index':
                entry = 20 + sum(data_width[field][scenario] for field in fields.split(','))
                per_page = max(1, ((block_size - 64) * utilization // 100) // entry)
                leaves = (count + per_page - 1) // per_page
                estimates.append(max(2, 1 + leaves + (leaves + 127) // 128))
            else:
                estimates.append(int(sample[0]) // block_size)
        low, high = estimates
        if high * block_size >= 2**30:
            raise ValueError(f'Projection crosses a 1 GiB segment boundary: {name}')
        forks = [('', low, high), ('_fsm', 0, 2 + (high + 3999) // 4000 if high else 0),
                 ('_vm', 0, (high + 32671) // 32672 if kind == 'table' else 0)]
        for (suffix, lo, hi), current in zip(forks, map(int, sample), strict=True):
            if hi or current:
                file_rows.append((owner, name, kind, path + suffix, current, lo * block_size, hi * block_size))
                projected[owner][0] += current
                projected[owner][1] += lo * block_size
                projected[owner][2] += hi * block_size

    size = int(db.rows('SELECT pg_database_size(current_database())')[0][0])
    sample_total, mid_total, max_total = map(sum, zip(*projected.values(), strict=True))
    overhead = size - sample_total
    write_csv('database_files.csv', ['Таблица', 'Отношение', 'Категория', 'Путь от PGDATA',
                                   'Учебная база, Б', 'План mid, Б', 'План max, Б'], file_rows)
    lines = [f'{table.replace("_", "\\_")} & {counts[table]} & {VOLUMES[table][0]:,} & {VOLUMES[table][1]:,}'
             f' & {projected[table][0] / 1024:.0f} & {projected[table][1] / 2**20:.2f}'
             f' & {projected[table][2] / 2**20:.2f} \\\\' for table in counts]
    lines += [r'\hline', rf'\textbf{{Всего}} & {sum(counts.values())} & & & {sample_total / 1024:.0f}'
              f' & {mid_total / 2**20:.2f} & {max_total / 2**20:.2f} \\\\']
    write_text(DOCS / 'razdely' / 'validation_sizes.tex',
               '\n'.join(lines).replace(',', r'\,').replace('.', ',') + '\n')
    macros = {
        'SampleBytes': size, 'MidBytes': mid_total + overhead, 'MaxBytes': max_total + overhead,
        'OverheadBytes': overhead, 'SampleMiB': f'{size / 2**20:.2f}',
        'MidMiB': f'{(mid_total + overhead) / 2**20:.2f}', 'MaxMiB': f'{(max_total + overhead) / 2**20:.2f}',
        'PgVersion': db.rows('SHOW server_version')[0][0].split()[0], 'PageBytes': block_size,
    }
    write_text(DOCS / 'razdely' / 'validation_metrics.tex', '\n'.join(
        f'\\newcommand{{\\validation{key}}}{{{str(value).replace(".", ",") if key.endswith("MiB") else value}}}'
        for key, value in macros.items()) + '\n')


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--psql', default='psql', help='psql executable (connects with PG* environment variables)')
    parser.add_argument('--font', default='DejaVuSansMono.ttf', help='monospace font with Cyrillic glyphs')
    args = parser.parse_args()
    db = Database(args.psql)
    columns, counts = schema_and_samples(db, args.font)
    table_listings()
    query_results(db, args.font)
    sizes(db, columns, counts)


if __name__ == '__main__':
    main()
