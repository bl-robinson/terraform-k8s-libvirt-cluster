<?xml version="1.0"?>
<!--
  Sets trustGuestRxFilters="yes" on macvtap (type="direct") interfaces, which
  the libvirt provider has no argument for.

  Without it the host ignores the guest's multicast filter, so macvtap drops
  neighbour solicitations for the node's static IPv6 address and the nodes
  can't reliably reach each other over IPv6. Needs the virtio NIC model.
-->
<xsl:stylesheet version="1.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
  <xsl:output omit-xml-declaration="yes" indent="yes"/>

  <xsl:template match="@*|node()">
    <xsl:copy>
      <xsl:apply-templates select="@*|node()"/>
    </xsl:copy>
  </xsl:template>

  <xsl:template match="/domain/devices/interface[@type='direct']">
    <xsl:copy>
      <xsl:apply-templates select="@*"/>
      <xsl:attribute name="trustGuestRxFilters">yes</xsl:attribute>
      <xsl:apply-templates select="node()"/>
    </xsl:copy>
  </xsl:template>
</xsl:stylesheet>
