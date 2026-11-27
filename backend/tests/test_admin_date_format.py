"""انحدار: استعلام يُنفَّذ بلا معاملات يجب ألا يحوي «%%».

mysql-connector لا يفك «%%» إلا عند تمرير معاملات؛ وبدونها يصل الرمز مضاعفًا إلى MariaDB فتعيد
DATE_FORMAT نص الصيغة حرفيًا. ظهر ذلك في شاشتي المشرف «المستخدمون» و«التقييمات» (2026-11-27).
"""
import ast
import unittest
from pathlib import Path

BACKEND = Path(__file__).resolve().parents[1]
ADMIN_DATE = "DATE_FORMAT({column}, '%Y-%m-%d %H:%i:%s') AS created_at"


def execute_calls(path):
    tree = ast.parse(path.read_text(encoding='utf-8'))
    for node in ast.walk(tree):
        if isinstance(node, ast.Call) and isinstance(node.func, ast.Attribute) and node.func.attr == 'execute' and node.args:
            sql = node.args[0]
            if isinstance(sql, ast.Constant) and isinstance(sql.value, str):
                yield node.lineno, sql.value, len(node.args) > 1 or bool(node.keywords)


class AdminDateFormatTests(unittest.TestCase):
    def test_no_doubled_percent_when_no_parameters_are_passed(self):
        offenders = [f'{path.name}:{line}' for path in sorted(BACKEND.glob('*.py'))
                     for line, sql, has_params in execute_calls(path) if '%%' in sql and not has_params]
        self.assertEqual(offenders, [])

    def test_admin_queries_ask_for_a_real_timestamp(self):
        sql = [text for _, text, _ in execute_calls(BACKEND / 'app.py')]
        for column, expected in (('pr.created_at', 2), ('u.created_at', 1)):
            self.assertEqual(sum(ADMIN_DATE.format(column=column) in text for text in sql), expected, column)


if __name__ == '__main__':
    unittest.main()
