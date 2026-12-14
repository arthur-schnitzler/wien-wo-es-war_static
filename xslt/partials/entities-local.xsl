<?xml version="1.0" encoding="UTF-8"?>
<!--
    Projektschicht über entities.xsl (aus schnitzler-chronik-static, synchronisiert mit
    check_entities_xsl.py). Hier stehen nur Einstellungen und Überschreibungen für
    Wien, wo es war; entities.xsl selbst bleibt unverändert.

    Die Ereignisse einer Entität stehen als note[@type='mentions'] in den Registerkopien
    (pyscripts/prepare_data.py), entities.xsl zeigt sie im Normalmodus an.
-->
<xsl:stylesheet xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
    xmlns:xs="http://www.w3.org/2001/XMLSchema" xmlns:tei="http://www.tei-c.org/ns/1.0"
    xmlns:mam="whatever" xmlns:map="http://www.w3.org/2005/xpath-functions/map"
    xmlns:array="http://www.w3.org/2005/xpath-functions/array"
    exclude-result-prefixes="#all" version="3.0">

    <xsl:import href="./entities.xsl"/>

    <xsl:param name="mentions-start-year" as="xs:integer" select="$start-year"/>
    <xsl:param name="mentions-end-year" as="xs:integer" select="$end-year"/>
    <!-- darüber nur Jahresblöcke mit Link in den gefilterten Kalender (Seiten bleiben unter 1 MB) -->
    <xsl:param name="mentions-max-inline" as="xs:integer" select="2500"/>
    <xsl:param name="mentions-tab-label" as="xs:string" select="'Ereignisse'"/>

    <!-- Filterparameter des Kalenders je Entitätstyp -->
    <xsl:function name="mam:kalender-param" as="xs:string">
        <xsl:param name="entity" as="element()"/>
        <xsl:sequence select="
                if ($entity/self::tei:person) then 'person'
                else if ($entity/self::tei:place) then 'ort'
                else if ($entity/self::tei:org) then 'institution'
                else 'werk'"/>
    </xsl:function>

    <xsl:template name="mentions-year-overflow">
        <xsl:param name="entity"/>
        <xsl:param name="year" as="xs:integer"/>
        <xsl:param name="year-count" as="xs:integer"/>
        <p class="mentions-overflow">
            <a href="kalender.html?ansicht=jahr&amp;datum={$year}&amp;{mam:kalender-param($entity)}={$entity/@xml:id}">
                <xsl:value-of select="$year-count"/>
                <xsl:text> Ereignisse </xsl:text>
                <xsl:value-of select="$year"/>
                <xsl:text> im Kalender zeigen</xsl:text>
            </a>
        </p>
    </xsl:template>

    <!-- „Im Kalender zeigen“ über dem Steckbrief -->
    <xsl:template name="kalender-knopf">
        <xsl:param name="entity" as="element()"/>
        <xsl:variable name="n" select="count($entity/tei:noteGrp[@type = 'ereignisse']/tei:note)"/>
        <xsl:if test="$n gt 0">
            <div class="entity-kalender d-flex justify-content-end">
                <a class="btn btn-sm btn-outline-secondary"
                    href="kalender.html?ansicht=zeitraum&amp;{mam:kalender-param($entity)}={$entity/@xml:id}">
                    <i class="bi bi-calendar3" aria-hidden="true"></i>
                    <xsl:text> </xsl:text>
                    <xsl:value-of select="if ($n = 1) then '1 Ereignis' else concat($n, ' Ereignisse')"/>
                    <xsl:text> im Kalender zeigen</xsl:text>
                </a>
            </div>
        </xsl:if>
    </xsl:template>

    <!-- ===== Relationen zwischen Personen und Werken =====
         Das Projekt hat keine relations.csv; die Urheberschaft steht in listbibl.xml als
         tei:author/@key mit @role (PMB-Relationstyp als Slug). Daraus werden hier
         rel-Einträge im Format von entities-setup.xsl erzeugt und dem Relationen-Index
         hinzugefügt. So zeigt eine Person ihre Werke unter ›Relationen‹ und ein Werk
         seine Urheber:innen (Bezeichnung der Gegenrichtung aus relations.json). -->

    <!-- Rolle (Slug) → Relationsname wie in relations.json -->
    <xsl:function name="mam:werk-rolle" as="xs:string">
        <xsl:param name="role" as="xs:string?"/>
        <xsl:choose>
            <xsl:when test="not(normalize-space($role)) or $role = ('hat-geschaffen', 'author')">hat geschaffen</xsl:when>
            <xsl:when test="$role = 'hat-geschaffen-vertonung'">hat vertont</xsl:when>
            <xsl:when test="$role = 'hat-geschaffen-textgrundlage-von'">hat die Textvorlage geschaffen zu</xsl:when>
            <xsl:when test="$role = 'hat-einen-beitrag-geschaffen-zu'">hat einen Beitrag geschaffen zu</xsl:when>
            <xsl:when test="$role = ('hat-ubersetzt', 'translator')">hat übersetzt</xsl:when>
            <xsl:when test="$role = ('hat-herausgegeben', 'editor')">hat herausgegeben</xsl:when>
            <xsl:when test="$role = ('hat-illustriert', 'illustrator')">hat illustriert</xsl:when>
            <xsl:when test="$role = 'hat-ein-vorwortnachwort-verfasst-zu'">hat ein Vorwort/Nachwort verfasst zu</xsl:when>
            <xsl:when test="$role = 'hat-unter-pseudonym-geschrieben'">hat unter Pseudonym geschrieben</xsl:when>
            <xsl:when test="$role = 'hat-unter-einem-kurzel-veroffentlicht'">hat unter einem Kürzel veröffentlicht</xsl:when>
            <xsl:when test="$role = 'hat-anonym-veroffentlicht'">hat anonym veröffentlicht</xsl:when>
            <xsl:otherwise>
                <xsl:sequence select="replace($role, '-', ' ')"/>
            </xsl:otherwise>
        </xsl:choose>
    </xsl:function>

    <xsl:variable name="werk-relationen" as="element(rel)*">
        <xsl:for-each select="$works//tei:bibl[starts-with(@xml:id, 'pmb')]">
            <xsl:variable name="werk-id" select="mam:pmb-num(string(@xml:id))"/>
            <xsl:variable name="titel" select="normalize-space((tei:title[@type = 'main'], tei:title)[1])"/>
            <xsl:for-each select="tei:author">
                <xsl:variable name="person-id"
                    select="mam:pmb-num(mam:to-pmb(replace(string((@key, @ref)[1]), '^#', '')))"/>
                <xsl:if test="matches($person-id, '^\d+$') and matches($werk-id, '^\d+$')">
                    <rel type="{mam:werk-rolle(@role)}"
                         src-id="{$person-id}" src-type="Person" src-name="{normalize-space(.)}"
                         tgt-id="{$werk-id}" tgt-type="Werk" tgt-name="{$titel}"/>
                </xsl:if>
            </xsl:for-each>
        </xsl:for-each>
    </xsl:variable>

    <!-- collect-relation-items wertet den Index nur aus, wenn $relations-lines nicht leer
         ist; die Markierungszeile wird beim Aufbau von $relations-doc übersprungen. -->
    <xsl:variable name="relations-lines" as="xs:string*" select="
            (if ($relations-csv-raw) then
                tokenize($relations-csv-raw, '\r?\n')[position() gt 1][normalize-space(.) != '']
            else
                (),
            if (exists($werk-relationen)) then '#listbibl' else ())"/>

    <xsl:variable name="relations-doc">
        <relations>
            <xsl:for-each select="$relations-lines[. != '#listbibl']">
                <xsl:variable name="f" select="mam:split-csv-line(.)"/>
                <xsl:if test="count($f) ge 17
                              and matches($f[10], '^\d+$')
                              and matches($f[16], '^\d+$')">
                    <rel type="{$f[2]}"
                         src-id="{$f[10]}" src-type="{$f[11]}" src-name="{$f[9]}"
                         tgt-id="{$f[16]}" tgt-type="{$f[17]}" tgt-name="{$f[15]}"/>
                </xsl:if>
            </xsl:for-each>
            <xsl:sequence select="$werk-relationen"/>
        </relations>
    </xsl:variable>

    <!-- Vokabular aus relations.json, ergänzt um Rollen, die dort fehlen -->
    <xsl:variable name="vocab-doc">
        <vocab>
            <xsl:if test="$vocab-raw">
                <xsl:variable name="json" select="parse-json($vocab-raw)" as="map(*)"/>
                <xsl:for-each select="map:keys($json)[matches(., '^[a-z]+relation$')]">
                    <xsl:variable name="cls" select="."/>
                    <xsl:for-each select="array:flatten($json($cls))[. instance of map(*)]">
                        <entry class="{$cls}" name="{.?name}" reverse="{.?name_reverse}"/>
                    </xsl:for-each>
                </xsl:for-each>
            </xsl:if>
            <entry class="personworkrelation" name="hat die Textvorlage geschaffen zu"
                reverse="nach einer Textvorlage von"/>
        </vocab>
    </xsl:variable>
</xsl:stylesheet>
