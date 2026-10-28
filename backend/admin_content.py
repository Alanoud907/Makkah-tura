"""نماذج إدارة المحتوى؛ أسماء الجداول والأعمدة محددة في قائمة ثابتة."""
import datetime
from decimal import Decimal
from urllib.parse import urlsplit
from flask import jsonify, request
from mysql.connector import IntegrityError


def field(key, ar, en, kind='text', required=False, relation=None):
    return dict(key=key, label_ar=ar, label_en=en, kind=kind, required=required, relation=relation)

RESOURCES = {
 'research': dict(table='place_research', pk=['place_id'], title_ar='ملخصات المعالم ومراجعها', title_en='Landmark summaries and sources', fields=[
  field('place_id','المعلم','Landmark','relation',True,'places'),
  field('summary_ar','ملخص عربي','Arabic summary','multiline',True), field('summary_en','ملخص إنجليزي','English summary','multiline'),
  field('source_name','اسم المرجع','Source name',required=True),field('source_url','رابط المرجع','Source URL','url',True),field('checked_on','تاريخ المراجعة','Review date','date',True)]),
 'shops': dict(table='heritage_shops', pk=['id'], title_ar='منافذ شراء التراث',title_en='Heritage shops',fields=[
  field('name_ar','اسم عربي','Arabic name',required=True),field('name_en','اسم إنجليزي','English name',required=True),
  field('address_ar','الموقع أو متجر إلكتروني بالعربي','Address or online store in Arabic','multiline',True),field('address_en','الموقع بالإنجليزي','Address in English','multiline',True),
  field('website_url','رابط المتجر','Store URL','url',True),field('maps_url','رابط الخريطة','Map URL','url'),
  field('source_name','مصدر التحقق','Verification source',required=True),field('source_url','رابط التحقق','Verification URL','url',True),
  field('checked_on','تاريخ التحقق','Checked date','date',True),field('is_active','إظهار المتجر','Show shop','bool')]),
 'links': dict(table='heritage_item_shops', pk=['heritage_item_id','shop_id'],title_ar='ربط المنتجات بالمتاجر',title_en='Product shop links',fields=[
  field('heritage_item_id','العنصر التراثي','Heritage item','relation',True,'items'),field('shop_id','المتجر','Shop','relation',True,'shops'),
  field('notes_ar','ما يباع والملاحظات بالعربي','Availability notes in Arabic','multiline',True),field('notes_en','الملاحظات بالإنجليزي','Notes in English','multiline',True)]),
 'categories': dict(table='heritage_categories',pk=['id'],title_ar='تصنيفات التراث',title_en='Heritage categories',fields=[
  field('name_ar','اسم عربي','Arabic name',required=True),field('name_en','اسم إنجليزي','English name',required=True),
  field('description_ar','وصف عربي','Arabic description','multiline'),field('description_en','وصف إنجليزي','English description','multiline'),field('icon','رمز التصنيف','Category icon'),field('sort_order','ترتيب العرض','Display order','integer')]),
 'items': dict(table='heritage_items',pk=['id'],title_ar='عناصر التراث',title_en='Heritage items',fields=[
  field('category_id','التصنيف','Category','relation',True,'categories'),field('title_ar','عنوان عربي','Arabic title',required=True),field('title_en','عنوان إنجليزي','English title',required=True),
  *[field(f'{key}_{lang}',f'{ar} {"عربي" if lang=="ar" else "إنجليزي"}',f'{en} ({lang})','multiline',key=='description') for key,ar,en in [('subtitle','عنوان فرعي','Subtitle'),('description','الوصف','Description'),('materials','المواد','Materials'),('tools','الأدوات','Tools'),('steps','الخطوات','Steps')] for lang in ['ar','en']],
  field('image','رابط الصورة أو مسار assets','Image URL or assets path','image'),field('source_name','اسم المصدر','Source name'),field('source_url','رابط المصدر','Source URL','url'),field('sort_order','ترتيب العرض','Display order','integer')]),
 'images': dict(table='place_images',pk=['id'],title_ar='الصور الإضافية للمعالم',title_en='Place galleries',fields=[
  field('place_id','المعلم','Landmark','relation',True,'places'),field('image','رابط الصورة أو مسار assets','Image URL or assets path','image',True),field('sort_order','ترتيب العرض','Display order','integer')]),
 'people': dict(table='place_people',pk=['id'],title_ar='الشخصيات المرتبطة بالمعالم',title_en='People associated with places',fields=[
  field('place_id','المعلم','Landmark','relation',True,'places'),field('name_ar','اسم عربي','Arabic name',required=True),field('name_en','اسم إنجليزي','English name',required=True),
  *[field(f'{key}_{lang}',f'{ar} {"عربي" if lang=="ar" else "إنجليزي"}',f'{en} ({lang})','multiline') for key,ar,en in [('role','الارتباط بالمكان','Association'),('description','الوصف','Description')] for lang in ['ar','en']],
  field('source_name','اسم المصدر','Source name'),field('source_url','رابط المصدر','Source URL','url'),field('sort_order','ترتيب العرض','Display order','integer')]),
}
RELATIONS = {'places':('places','name','name_en'),'categories':('heritage_categories','name_ar','name_en'),'items':('heritage_items','title_ar','title_en'),'shops':('heritage_shops','name_ar','name_en')}
LIMITS={'name_ar':200,'name_en':200,'title_ar':200,'title_en':200,'source_name':255,'subtitle_ar':255,'subtitle_en':255,'role_ar':255,'role_en':255,'image':500,'icon':100}


def serial(value):
    if isinstance(value, dict): return {k:serial(v) for k,v in value.items()}
    if isinstance(value, (list, tuple)): return [serial(v) for v in value]
    if isinstance(value, (datetime.date,datetime.datetime)): return value.isoformat()
    if isinstance(value, Decimal): return float(value)
    return value


def valid_url(value):
    parts=urlsplit(value)
    if parts.scheme not in ('http','https') or not parts.hostname or parts.username or parts.password:
        raise ValueError('الرابط يجب أن يبدأ بـ http أو https / Invalid URL')
    return value


def clean(schema, data, existing=None):
    if not isinstance(data, dict): raise ValueError('JSON object required')
    existing=existing or {}; out={}
    for f in schema['fields']:
        k=f['key'];raw=data.get(k,existing.get(k));kind=f['kind']
        if kind=='bool':
            if raw is None: raw=1
            if raw not in (True,False,0,1,'0','1'):raise ValueError(k+' must be 0 or 1')
            out[k]=int(raw);continue
        if kind in ('relation','integer'):
            if raw in ('',None): raw=0
            if isinstance(raw,bool) or not str(raw).isdigit():raise ValueError(k+' must be an integer')
            out[k]=int(raw)
            if out[k]<0 or (kind=='relation' and out[k]==0):raise ValueError(k+' is required')
            continue
        value='' if raw is None else str(raw).strip()
        if f['required'] and not value:raise ValueError(k+' is required')
        maxlen=150 if schema['table'] in ('heritage_categories','place_people') and k in ('name_ar','name_en') else LIMITS.get(k,20000)
        if len(value)>maxlen:raise ValueError(k+' is too long')
        if value and kind=='date':datetime.date.fromisoformat(value)
        if value and kind=='url':valid_url(value)
        if value and kind=='image':
            if not value.startswith('assets/') or '..' in value:valid_url(value)
        out[k]=value or None
    return out


def register_admin_content(app, connect, read_admin):
    def handle(operation):
        connection=cursor=None
        try:
            _,error=read_admin()
            if error is not None:return error
            connection=connect();cursor=connection.cursor(dictionary=True)
            response,status=operation(cursor)
            connection.commit()
            return jsonify(serial(response)),status
        except (ValueError,TypeError) as e:
            if connection is not None:connection.rollback()
            return jsonify(success=False,error=str(e)),400
        except IntegrityError:
            if connection is not None:connection.rollback()
            return jsonify(success=False,error='ارتباط غير موجود أو سجل مكرر / Missing relation or duplicate record'),409
        except Exception:
            if connection is not None:connection.rollback()
            app.logger.exception('Admin content operation failed')
            return jsonify(success=False,error='تعذر حفظ أو تحميل المحتوى / Content unavailable'),500
        finally:
            if cursor is not None:cursor.close()
            if connection is not None:connection.close()

    @app.get('/admin/content/catalog')
    def catalog():
        def op(cursor):
            options={}
            for key,(table,ar,en) in RELATIONS.items():
                cursor.execute(f'SELECT id,{ar} AS label_ar,{en} AS label_en FROM {table} ORDER BY id')
                options[key]=cursor.fetchall()
            return dict(success=True,resources=RESOURCES,options=options),200
        return handle(op)

    @app.route('/admin/content/<resource>',methods=['GET','POST'])
    @app.route('/admin/content/<resource>/<record_key>',methods=['PUT','DELETE'])
    def records(resource,record_key=None):
        def op(cursor):
            if resource not in RESOURCES:return dict(success=False,error='Not found'),404
            cfg=RESOURCES[resource];table=cfg['table'];pk=cfg['pk'];existing=None
            if record_key is not None:
                bits=record_key.split(':')
                if len(bits)!=len(pk) or any(not x.isdigit() or int(x)<=0 for x in bits):raise ValueError('Invalid record key')
                values=tuple(int(x) for x in bits);where=' AND '.join(f'{x} = %s' for x in pk)
                cursor.execute(f'SELECT * FROM {table} WHERE {where}',values);existing=cursor.fetchone()
                if not existing:return dict(success=False,error='Not found'),404
            if request.method=='GET':
                if resource=='research':
                    cursor.execute('SELECT r.*,p.name,p.name_en,p.historical_info AS summary_ar,p.historical_info_en AS summary_en FROM place_research r JOIN places p ON p.id=r.place_id ORDER BY r.place_id')
                else:cursor.execute(f'SELECT * FROM {table} ORDER BY '+','.join(pk))
                return dict(success=True,records=cursor.fetchall()),200
            if request.method=='DELETE':
                cursor.execute(f'DELETE FROM {table} WHERE {where}',values)
                return dict(success=True),200
            if existing and resource=='research':
                cursor.execute('SELECT historical_info AS summary_ar,historical_info_en AS summary_en FROM places WHERE id=%s',(existing['place_id'],));existing.update(cursor.fetchone())
            payload=clean(cfg,request.get_json(silent=True),existing)
            if existing:
                for k in pk:
                    if k in payload and payload[k]!=existing[k]:raise ValueError('لا يمكن تغيير مفتاح الربط أثناء التعديل / Relation key cannot change')
            summaries={k:payload.pop(k) for k in ['summary_ar','summary_en'] if k in payload}
            if resource=='research':
                cursor.execute('UPDATE places SET historical_info=%s,historical_info_en=%s WHERE id=%s',(summaries['summary_ar'],summaries['summary_en'],payload['place_id']))
            cols=list(payload)
            if request.method=='POST':
                cursor.execute(f'INSERT INTO {table} ('+','.join(cols)+') VALUES ('+','.join(['%s']*len(cols))+')',tuple(payload[k] for k in cols))
                key=':'.join(str(payload[k]) if k in payload else str(cursor.lastrowid) for k in pk)
                return dict(success=True,record_key=key),201
            cursor.execute(f'UPDATE {table} SET '+','.join(k+'=%s' for k in cols)+f' WHERE {where}',tuple(payload[k] for k in cols)+values)
            return dict(success=True,record_key=record_key),200
        return handle(op)
