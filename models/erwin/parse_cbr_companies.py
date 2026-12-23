"""Export the Bank of Russia's credit institution register. Requires lxml."""

import argparse
import csv
import re
from datetime import datetime
from pathlib import Path
from urllib.request import urlopen

from lxml import html

URL = "https://www.cbr.ru/banking_sector/credit/FullCoList/"
HERE = Path(__file__).resolve().parent
FIELDS = ("Наименование", "ОГРН", "Регистрационный номер", "Статус лицензии")


def cells(row):
    return [" ".join(c.text_content().split()) for c in row.xpath("./th|./td")]


def parse(page):
    doc = html.fromstring(page.decode("utf-8-sig"))
    title = " ".join(doc.xpath("string(//h1)").split())
    match = re.search(r"по состоянию на (\d{2}\.\d{2}\.\d{4})", title)
    if not match:
        raise ValueError("Не найдена дата реестра Банка России")
    day = datetime.strptime(match[1], "%d.%m.%Y").date().isoformat()
    for table in doc.xpath("//table"):
        rows = table.xpath(".//tr")
        if not rows or not set(FIELDS).issubset(header := cells(rows[0])):
            continue
        columns = [header.index(field) for field in FIELDS]
        result = []
        for row in rows[1:]:
            values = cells(row)
            if len(values) != len(header):
                raise ValueError("Изменился формат строки реестра")
            name, ogrn, number, status = (values[i] for i in columns)
            if not name or (ogrn and not re.fullmatch(r"[0-9]{13}", ogrn)):
                raise ValueError(f"Проверьте строку реестра {values[0]}")
            result.append((name, ogrn, number, status, day))
        if result:
            return result
    raise ValueError("Не найдена таблица кредитных организаций")


def export(page, directory):
    records = parse(page)
    active = [r for r in records if r[3] == "Действующая" and r[1]]
    if not active or len({r[1] for r in active}) != len(active):
        raise ValueError("Пустая выборка или повторяющиеся ОГРН")
    for suffix, rows in (("", records), ("_active", active)):
        file = directory / f"cbr_companies{suffix}.csv"
        with file.open("w", encoding="utf-8-sig", newline="") as out:
            writer = csv.writer(out, delimiter=";", lineterminator="\n")
            writer.writerow((*FIELDS, "Дата реестра"))
            writer.writerows(rows)
        print(file.name, records[0][-1], len(rows))


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--html", type=Path, help="Local copy of FullCoList")
    parser.add_argument("--out", type=Path, default=HERE)
    args = parser.parse_args()
    if args.html:
        data = args.html.read_bytes()
    else:
        with urlopen(URL, timeout=30) as response:
            data = response.read()
    export(data, args.out)
